import Foundation
import Observation

/// Owns presentation state without exposing storage objects to SwiftUI.
@MainActor @Observable
final class DashboardModel {
    enum State {
        case loading, ready(MedicalHistory), failed
    }

    var member: FamilyMember
    private let repository: any HistoryRepository
    private(set) var state = State.loading

    init(member: FamilyMember, repository: any HistoryRepository) {
        self.member = member
        self.repository = repository
    }

    func load() async {
        state = .loading
        do {
            let history = try await repository.history(for: member.scope)
            try Task.checkCancellation()
            state = .ready(history)
        } catch {
            if !Task.isCancelled { state = .failed }
        }
    }

    private func writer() throws -> any RecordRepository {
        guard let writer = repository as? any RecordRepository else { throw MediFileError.itemUnavailable }
        return writer
    }

    func save(_ record: MedicalRecord, attachment: Data?) async throws {
        guard record.scope == member.scope else { throw MediFileError.profileUnavailable }
        try await writer().save(record, file: attachment)
        await refresh()
    }

    func attachment(_ id: UUID) async throws -> Data {
        try await writer().attachment(for: id, scope: member.scope)
    }

    func togglePin(_ record: MedicalRecord) async throws {
        guard record.scope == member.scope else { throw MediFileError.profileUnavailable }
        try await writer().setPinned(!record.isPinned, id: record.id, scope: member.scope)
        await refresh()
    }

    func remove(_ id: UUID) async throws {
        try await writer().removeRecord(id, scope: member.scope)
        await refresh()
    }

    /// Preserve the tab and navigation stack while refreshing after a mutation.
    func refresh() async {
        do {
            state = .ready(try await repository.history(for: member.scope))
        } catch {
            state = .failed
        }
    }

    static func demo() -> DashboardModel {
        let member = FamilyMember(scope: ProfileScope(accountID: "demo", profileID: UUID()), name: "Alex")
        return DashboardModel(member: member, repository: SampleHistoryRepository(member: member, referenceDate: .now))
    }
}
