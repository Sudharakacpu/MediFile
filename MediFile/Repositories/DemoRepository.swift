import Foundation

/// Seeds a dedicated local database once. Subsequent launches preserve edits and deletions.
struct DemoRepository: RecordRepository {
    func save(_ record: MedicalRecord, file: Data?) async throws {
        guard record.scope == Self.member.scope else { throw MediFileError.profileUnavailable }
        try await store.save(record, file: file)
    }

    func attachment(for id: UUID, scope: ProfileScope) async throws -> Data {
        guard scope == Self.member.scope else { throw MediFileError.profileUnavailable }
        return try await store.attachment(for: id, scope: scope)
    }

    func setPinned(_ pinned: Bool, id: UUID, scope: ProfileScope) async throws {
        guard scope == Self.member.scope else { throw MediFileError.profileUnavailable }
        try await store.setPinned(pinned, id: id, scope: scope)
    }

    func removeRecord(_ id: UUID, scope: ProfileScope) async throws {
        guard scope == Self.member.scope else { throw MediFileError.profileUnavailable }
        try await store.removeRecord(id, scope: scope)
    }

    nonisolated static let member = FamilyMember(
        scope: ProfileScope(accountID: "demo", profileID: UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1))),
        name: "Alex"
    )
    static let sharedStore = HistoryStore(url: URL.applicationSupportDirectory
        .appending(path: "MediFileDemo/History.sqlite"))

    private var store: HistoryStore { Self.sharedStore }

    func history(for scope: ProfileScope) async throws -> MedicalHistory {
        guard scope == Self.member.scope else { throw MediFileError.profileUnavailable }
        if try await store.members(account: scope.accountID).isEmpty {
            let samples = SampleHistoryRepository(member: Self.member, referenceDate: .now)
            let history = try await samples.history(for: scope)
            try await store.create(Self.member, initial: history)
        }
        return try await store.history(for: scope)
    }
}
