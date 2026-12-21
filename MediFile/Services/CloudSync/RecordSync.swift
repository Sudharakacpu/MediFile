import CryptoKit
import Foundation

enum SyncFailure: Error {
    case configuration, authentication, permission, conflict, invalidData, server
}

/// Profile IDs remain device-local. The authenticated user's primary history has a stable remote path.
struct CloudRecord: Codable, Equatable {
    let title: String
    let category: String
    let milliseconds: Int64
    let notes: String
    let digest: Data?
    let tags: String?

    init(_ record: MedicalRecord) {
        title = record.title
        category = record.category.rawValue
        milliseconds = Int64((record.date.timeIntervalSince1970 * 1000).rounded())
        notes = record.verifiedText
        digest = record.fileDigest
        tags = record.tags.isEmpty ? nil : record.tags
    }

    func local(id: UUID, scope: ProfileScope) throws -> MedicalRecord {
        guard let category = RecordCategory(rawValue: category), !title.isEmpty else { throw SyncFailure.invalidData }
        return MedicalRecord(id: id, scope: scope, title: title, category: category,
                             date: Date(timeIntervalSince1970: Double(milliseconds) / 1000), verifiedText: notes, tags: tags ?? "")
    }
}

/// A nil record marks a deletion without retaining the medical contents.
struct CloudVersion: Codable {
    let record: CloudRecord?
    let object: UUID?
    let revision: String
}

@MainActor protocol CloudTransport {
    func list() async throws -> [UUID: CloudVersion]
    func write(_ id: UUID, record: CloudRecord?, object: UUID?, revision: String?) async throws -> CloudVersion
    func upload(_ id: UUID, data: Data) async throws
    func download(_ id: UUID) async throws -> Data
    func delete(_ id: UUID) async throws
}

/// A protected checkpoint plus Core Data form a coalescing offline queue.
/// Only changes since the last acknowledged version are sent on the next sync.
@MainActor final class RecordSync {
    private struct Journal: Codable {
        var versions: [UUID: CloudVersion] = [:]
        var cleanup: Set<UUID> = []
        var inFlight: [UUID: CloudVersion] = [:]
    }

    private let local: HistoryStore
    private let scope: ProfileScope
    private let file: URL
    private var journal: Journal

    init(local: HistoryStore, scope: ProfileScope, directory: URL = .applicationSupportDirectory) throws {
        guard scope.accountID != "demo" else { throw SyncFailure.authentication }
        self.local = local
        self.scope = scope
        let key = SHA256.hash(data: Data(scope.accountID.utf8)).map { String(format: "%02x", $0) }.joined()
        file = directory.appending(path: "\(key)-\(scope.profileID).sync")
        journal = FileManager.default.fileExists(atPath: file.path)
            ? try JSONDecoder().decode(Journal.self, from: Data(contentsOf: file)) : Journal()
    }

    private func checkpoint() throws {
        try JSONEncoder().encode(journal).write(to: file, options: [.atomic, .completeFileProtection])
    }

    private func snapshot() async throws -> [UUID: CloudRecord] {
        let history = try await local.history(for: scope)
        return Dictionary(uniqueKeysWithValues: history.records.map { ($0.id, CloudRecord($0)) })
    }

    func pending() async throws -> Int {
        let records = try await snapshot()
        return Set(records.keys).union(journal.versions.keys).filter {
            records[$0] != journal.versions[$0]?.record
        }.count + journal.cleanup.count
    }

    func run(_ cloud: any CloudTransport) async throws {
        let records = try await snapshot()
        let remote = try await cloud.list()
        // Recover a committed write whose network acknowledgement was lost.
        for (id, attempt) in journal.inFlight {
            if let saved = remote[id], saved.record == attempt.record, saved.object == attempt.object {
                journal.versions[id] = saved
            }
            journal.inFlight[id] = nil
        }
        try checkpoint()
        let ids = Set(records.keys).union(remote.keys).union(journal.versions.keys)
        var current = remote
        var conflict = false
        for id in ids {
            try Task.checkCancellation()
            let mine = records[id]
            let theirs = remote[id]
            let base = journal.versions[id]
            if mine == theirs?.record {
                journal.versions[id] = theirs
            } else if mine == base?.record, let theirs {
                try await pull(id, version: theirs, cloud: cloud)
                journal.versions[id] = theirs
            } else if theirs?.revision == base?.revision ||
                        (theirs?.revision.hasPrefix("sdk-") == true && base != nil &&
                         base?.revision.hasPrefix("sdk-") == false &&
                         theirs?.record == base?.record && theirs?.object == base?.object) {
                try await push(id, record: mine, previous: theirs, cloud: cloud)
                current[id] = journal.versions[id]
            } else {
                conflict = true
                continue
            }
            try checkpoint()
        }
        // Only delete retired, uniquely named blobs after Firestore acknowledges a replacement.
        let referenced = Set(current.values.compactMap(\.object))
        for id in journal.cleanup {
            try Task.checkCancellation()
            if !referenced.contains(id) { try await cloud.delete(id) }
            journal.cleanup.remove(id)
            try checkpoint()
        }
        if conflict { throw SyncFailure.conflict }
    }

    private func push(_ id: UUID, record: CloudRecord?, previous: CloudVersion?,
                      cloud: any CloudTransport) async throws {
        var object = previous?.object
        if record?.digest != previous?.record?.digest {
            if let old = object { journal.cleanup.insert(old) }
            object = nil
            if let digest = record?.digest {
                let data = try await local.attachment(for: id, scope: scope)
                guard Data(SHA256.hash(data: data)) == digest else { throw SyncFailure.invalidData }
                let next = UUID()
                journal.cleanup.insert(next)
                try checkpoint()
                try await cloud.upload(next, data: data)
                object = next
            }
            try checkpoint()
        }
        try Task.checkCancellation()
        journal.inFlight[id] = CloudVersion(record: record, object: object, revision: "")
        try checkpoint()
        journal.versions[id] = try await cloud.write(id, record: record, object: object, revision: previous?.revision)
        journal.inFlight[id] = nil
        if let object { journal.cleanup.remove(object) }
    }

    private func pull(_ id: UUID, version: CloudVersion, cloud: any CloudTransport) async throws {
        guard let record = version.record else {
            try await local.removeRecord(id, scope: scope)
            return
        }
        var data: Data?
        if let object = version.object {
            let bytes = try await cloud.download(object)
            guard Data(SHA256.hash(data: bytes)) == record.digest else { throw SyncFailure.invalidData }
            data = try await Task.detached { try DocumentImport.validate(bytes) }.value
        } else if record.digest != nil { throw SyncFailure.invalidData }
        try Task.checkCancellation()
        try await local.persist(record.local(id: id, scope: scope), file: data, replacingAttachment: true)
    }
}
