import Foundation
import Observation

/// Only an unlocked account can initiate a transfer. Leaving the app cancels it.
@MainActor @Observable
final class SyncModel {
    private let store: HistoryStore
    private let scope: ProfileScope
    private let vault: any SessionVault
    private var task: Task<Void, Never>?
    private(set) var pending: Int?
    private(set) var message: LocalizedStringResource?
    var running: Bool { task != nil }

    init(store: HistoryStore, scope: ProfileScope, vault: any SessionVault) {
        self.store = store
        self.scope = scope
        self.vault = vault
    }

    func updateCount() async {
        do {
            pending = try await RecordSync(local: store, scope: scope).pending()
            if let pending, pending > 0, !running { message = "Local changes are waiting to sync." }
        } catch {
            pending = nil
            message = "Unable to read the local sync queue."
        }
    }

    func start(dashboard: DashboardModel) {
        guard !running, dashboard.member.scope == scope else { return }
        message = nil
        task = Task {
            defer { task = nil }
            do {
                let remote = try await FirebaseTransport.connect(scope: scope, vault: vault)
                let sync = try RecordSync(local: store, scope: scope)
                try await sync.run(remote)
                message = "Records synced."
            } catch SyncFailure.authentication {
                message = "Your session expired. Sign out and sign in again."
            } catch SyncFailure.configuration {
                message = "Check the Firebase project and storage bucket configuration."
            } catch SyncFailure.conflict {
                message = "Changes conflict. Both copies are preserved. Review the other device before retrying."
            } catch SyncFailure.permission {
                message = "Access denied. Check your account and Firebase rules."
            } catch MediFileError.duplicateFile {
                message = "A downloaded file already exists in this profile. Check duplicate records."
            } catch is URLError {
                message = "Connection interrupted. Your local changes are saved. Retry when online."
            } catch {
                message = "Sync incomplete. Check Firebase settings and retry."
            }
            if Task.isCancelled { message = "Sync stopped. Retry to finish pending changes." }
            await dashboard.refresh()
            await updateCount()
        }
    }

    func cancel() { task?.cancel() }
}
