import Foundation
import CryptoKit
import FirebaseCore
import FirebaseAuth
@preconcurrency import FirebaseFirestore
@preconcurrency import FirebaseStorage

/// Server reads and transactions keep the protected Core Data store as the only persistent cache.
@MainActor final class FirebaseTransport: CloudTransport {
    private let db: Firestore
    private let uid: String
    private let files: StorageReference
    private var records: CollectionReference { db.collection("users").document(uid).collection("records") }

    private static let database: Firestore = {
        let database = Firestore.firestore()
        let settings = database.settings
        settings.cacheSettings = MemoryCacheSettings()
        database.settings = settings
        return database
    }()

    private init(uid: String) {
        self.uid = uid
        db = Self.database
        files = Storage.storage().reference().child("users").child(uid).child("attachments")
    }

    static func connect(scope: ProfileScope, vault: any SessionVault) async throws -> FirebaseTransport {
        guard let app = FirebaseApp.app(), let project = app.options.projectID,
              let bucket = app.options.storageBucket, !bucket.isEmpty else { throw SyncFailure.configuration }
        guard let saved = try vault.read(), saved.project == project,
              scope.accountID == project + "/" + saved.localId,
              let user = Auth.auth().currentUser, user.uid == saved.localId else { throw SyncFailure.authentication }
        do {
            _ = try await user.getIDToken()
        } catch {
            if (error as NSError).code == AuthErrorCode.networkError.rawValue { throw URLError(.notConnectedToInternet) }
            throw SyncFailure.authentication
        }
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == user.uid else { throw SyncFailure.authentication }
        return FirebaseTransport(uid: user.uid)
    }

    private func checkSession() throws {
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == uid else { throw SyncFailure.authentication }
    }

    /// Hash the exact stored fields so existing two-field Firestore documents remain compatible.
    private nonisolated static func revision(_ metadata: String, _ object: String) -> String {
        "sdk-" + Data(SHA256.hash(data: Data((metadata + "\n" + object).utf8))).base64EncodedString()
    }

    private func mapped(_ error: Error) -> Error {
        let ns = error as NSError
        if ns.domain == "MediFile.Conflict" { return SyncFailure.conflict }
        if ns.domain == FirestoreErrorDomain {
            switch FirestoreErrorCode.Code(rawValue: ns.code) {
            case .permissionDenied: return SyncFailure.permission
            case .unauthenticated: return SyncFailure.authentication
            case .unavailable, .deadlineExceeded: return URLError(.cannotConnectToHost)
            case .aborted, .failedPrecondition: return SyncFailure.conflict
            default: break
            }
        }
        if ns.domain == StorageErrorDomain {
            switch StorageErrorCode(rawValue: ns.code) {
            case .unauthorized: return SyncFailure.permission
            case .unauthenticated: return SyncFailure.authentication
            case .retryLimitExceeded: return URLError(.timedOut)
            default: break
            }
        }
        return error
    }

    func list() async throws -> [UUID: CloudVersion] {
        try checkSession()
        var result: [UUID: CloudVersion] = [:]
        var query: Query = records.order(by: FieldPath.documentID()).limit(to: 100)
        do {
            while true {
                let page = try await query.getDocuments(source: .server)
                try checkSession()
                for document in page.documents {
                    let fields = document.data()
                    guard let id = UUID(uuidString: document.documentID),
                          let metadata = fields["metadata"] as? String,
                          let key = fields["object"] as? String else { throw SyncFailure.invalidData }
                    let record = try JSONDecoder().decode(CloudRecord?.self, from: Data(metadata.utf8))
                    let object = UUID(uuidString: key)
                    guard (key.isEmpty || object != nil), (record?.digest == nil) == (object == nil) else {
                        throw SyncFailure.invalidData
                    }
                    result[id] = CloudVersion(record: record, object: object, revision: Self.revision(metadata, key))
                }
                guard page.documents.count == 100, let last = page.documents.last else { break }
                query = query.start(afterDocument: last)
            }
            return result
        } catch { throw mapped(error) }
    }

    func write(_ id: UUID, record: CloudRecord?, object: UUID?, revision: String?) async throws -> CloudVersion {
        try checkSession()
        let metadata = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
        let key = object?.uuidString ?? ""
        let ref = records.document(id.uuidString)
        do {
            _ = try await db.runTransaction { @Sendable transaction, failure in
                do {
                    let snapshot = try transaction.getDocument(ref)
                    if snapshot.exists {
                        guard let old = snapshot.data()?["metadata"] as? String,
                              let blob = snapshot.data()?["object"] as? String,
                              Self.revision(old, blob) == revision else {
                            throw NSError(domain: "MediFile.Conflict", code: 1)
                        }
                    } else if revision != nil {
                        throw NSError(domain: "MediFile.Conflict", code: 1)
                    }
                    transaction.setData(["metadata": metadata, "object": key], forDocument: ref)
                } catch {
                    failure?.pointee = error as NSError
                }
                return nil
            }
            return CloudVersion(record: record, object: object, revision: Self.revision(metadata, key))
        } catch { throw mapped(error) }
    }

    func upload(_ id: UUID, data: Data) async throws {
        try checkSession()
        let metadata = StorageMetadata()
        metadata.contentType = "application/octet-stream"
        do { _ = try await files.child(id.uuidString).putDataAsync(data, metadata: metadata) }
        catch { throw mapped(error) }
    }

    func download(_ id: UUID) async throws -> Data {
        try checkSession()
        do { return try await files.child(id.uuidString).data(maxSize: Int64(DocumentImport.maximumBytes)) }
        catch { throw mapped(error) }
    }

    func delete(_ id: UUID) async throws {
        try checkSession()
        do { try await files.child(id.uuidString).delete() }
        catch {
            let ns = error as NSError
            if ns.domain == StorageErrorDomain, ns.code == StorageErrorCode.objectNotFound.rawValue { return }
            throw mapped(error)
        }
    }
}
