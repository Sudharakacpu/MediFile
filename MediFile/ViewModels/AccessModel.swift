import Foundation
import Observation

/// A fresh local unlock is required after backgrounding, including offline launches.
@MainActor @Observable
final class AccessModel {
    enum Phase { case startup, signedOut, locked, open }
    private(set) var phase = Phase.startup
    private(set) var dashboard: DashboardModel?
    private(set) var sync: SyncModel?
    private(set) var isDemo = false
    private(set) var busy = false
    var message: LocalizedStringResource?
    private let accounts: any AccountService
    private let vault: any SessionVault
    private let device: any DeviceUnlocking
    private let store: HistoryStore
    var route: WidgetRoute?
    private var resumeScope: ProfileScope?
    private var generation = 0
    private(set) var family: [FamilyMember] = []
    private let reminders: any VisitReminding
    private var restoredReminders = false
    private var activeStore: HistoryStore { isDemo ? DemoRepository.sharedStore : store }
    var familyError: LocalizedStringResource?

    init(accounts: any AccountService = FirebaseAccountService(),
         vault: any SessionVault = KeychainVault(),
         reminders: any VisitReminding = VisitReminders(),
         device: any DeviceUnlocking = DeviceUnlock(),
         store: HistoryStore = HistoryStore(url: URL.applicationSupportDirectory.appending(path: "MediFile/History.sqlite"))) {
        self.reminders = reminders
        self.accounts = accounts
        self.vault = vault
        self.device = device
        self.store = store
    }

    var configured: Bool { accounts.project != nil }
    var canUnlock: Bool { device.available }

    func restore() {
        guard phase == .startup else { return }
        do {
            phase = try vault.read() == nil ? .signedOut : .locked
        } catch {
            phase = .locked
            message = "Unable to read the saved session. Unlock your device and retry."
        }
    }

    func demo() {
        guard phase == .signedOut, !busy else { return }
        isDemo = true
        message = nil
        dashboard = DashboardModel(member: DemoRepository.member, repository: DemoRepository())
        phase = .open
    }

    func authenticate(email: String, password: String, registering: Bool) async {
        guard phase == .signedOut, !busy else { return }
        guard device.available else {
            message = "Set a device passcode before signing in."
            return
        }
        let attempt = generation
        busy = true
        defer { busy = false }
        do {
            let result = try await accounts.authenticate(email: email, password: password, registering: registering)
            guard generation == attempt else {
                try accounts.signOut()
                return
            }
            do {
                try vault.save(result)
            } catch {
                try? accounts.signOut()
                throw AccessError.storage
            }
            phase = .locked
            message = nil
            await unlockSession(attempt)
        } catch {
            guard generation == attempt else { return }
            switch error {
            case AccessError.configuration: message = "Firebase Authentication is unavailable. Check the project settings and enable Email/Password sign-in in Firebase Console."
            case AccessError.existingAccount: message = "This email is already registered. Choose Sign in."
            case AccessError.invalidEmail: message = "Enter a valid email address."
            case AccessError.weakPassword: message = "Choose a stronger password that meets the account requirements."
            case AccessError.rejected: message = "Check your email and password. If you already have an account, try signing in."
            case AccessError.throttled: message = "Too many attempts. Please wait before trying again."
            case AccessError.storage: message = "Account verified, but the session could not be saved. Try signing in again."
            default: message = "Could not reach the account service. Check your connection and try again."
            }
        }
    }

    func unlock() async {
        guard phase == .locked, !busy else { return }
        busy = true
        defer { busy = false }
        await unlockSession(generation)
    }

    private func unlockSession(_ attempt: Int) async {
        do {
            try await device.verify()
            guard generation == attempt else { return }
            if isDemo {
                dashboard = DashboardModel(member: DemoRepository.member, repository: DemoRepository())
            } else {
                guard let saved = try vault.read(), saved.project == accounts.project else {
                    message = "Saved session unavailable. Sign out and sign in again."
                    return
                }
                let account = saved.project + "/" + saved.localId
                let members = try await store.members(account: account)
                let member = members.first(where: { !$0.isDependent }) ?? FamilyMember(
                    scope: ProfileScope(accountID: account, profileID: UUID()), name: String(localized: "My profile")
                )
                if !members.contains(where: { !$0.isDependent }) { try await store.create(member) }
                guard generation == attempt else { return }
                dashboard = DashboardModel(member: member, repository: store)
                sync = SyncModel(store: store, scope: member.scope, vault: vault)
            }
            message = nil
            phase = .open
        } catch {
            if generation == attempt { message = "MediFile remains locked. Please try again." }
        }
    }

    /// Ignore late network and biometric callbacks after a lock or sign-out.
    func lock() {
        if let dashboard { resumeScope = dashboard.member.scope }
        generation += 1
        device.cancel()
        sync?.cancel()
        sync = nil
        family = []
        familyError = nil
        dashboard = nil
        message = nil
        if phase == .open { phase = .locked }
    }

    /// The original profile is the only one mapped to the current Firebase collection.
    func select(_ member: FamilyMember) {
        guard phase == .open, sync?.running != true,
              member.scope.accountID == dashboard?.member.scope.accountID,
              let current = family.first(where: { $0.scope == member.scope }) else { return }
        if current.scope != dashboard?.member.scope { WidgetSummary.clear() }
        sync = isDemo || current.isDependent ? nil : SyncModel(store: store, scope: current.scope, vault: vault)
        dashboard = DashboardModel(member: current, repository: activeStore)
    }

    func loadFamily() async {
        guard let member = dashboard?.member else { return }
        let attempt = generation
        do {
            let members = try await activeStore.members(account: member.scope.accountID)
            guard attempt == generation else { return }
            family = members
            if let resumeScope, let previous = members.first(where: { $0.scope == resumeScope }) {
                self.resumeScope = nil
                if previous.scope != member.scope {
                    select(previous)
                    return
                }
            }
            if !restoredReminders {
                let database = activeStore
                for profile in members {
                    let history = try await database.history(for: profile.scope)
                    for visit in history.appointments where (visit.reminderDate ?? .distantPast) > .now {
                        guard generation == attempt, !Task.isCancelled else { return }
                        do {
                            try await reminders.schedule(visit)
                            if generation != attempt { reminders.cancel([visit.id]) }
                        } catch {
                            familyError = "Some reminders could not be restored. Check notification permissions."
                        }
                    }
                }
                guard generation == attempt else { return }
                restoredReminders = true
            }
            if dashboard?.member.scope == member.scope,
               let saved = members.first(where: { $0.scope == member.scope }) {
                dashboard?.member = saved
            }
        } catch { familyError = "Could not load profiles." }
    }

    /// Commit both fields together and keep the current navigation state.
    func updateProfile(_ member: FamilyMember, name: String, photo: Data?) async throws {
        guard dashboard?.member.scope == member.scope else { throw MediFileError.invalidInput }
        let attempt = generation
        try await activeStore.rename(member.scope, to: name, photo: photo, updatePhoto: true)
        guard generation == attempt else { return }
        await loadFamily()
    }

    func saveProfile(_ original: FamilyMember?, name: String) async {
        guard let account = dashboard?.member.scope.accountID else { return }
        let database = activeStore
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if let original {
                guard original.scope.accountID == account else { return }
                try await database.rename(original.scope, to: value)
            } else {
                let scope = ProfileScope(accountID: account, profileID: UUID())
                try await database.create(FamilyMember(scope: scope, name: value, isDependent: true))
            }
            await loadFamily()
        } catch { familyError = "Could not save the profile." }
    }

    func removeProfile(_ member: FamilyMember) async {
        guard family.contains(where: { $0.scope == member.scope && $0.isDependent }),
              let primary = family.first(where: { !$0.isDependent }) else { return }
        let database = activeStore
        do {
            let visits = try await database.history(for: member.scope).appointments
            try await database.delete(.profile, for: member.scope)
            reminders.cancel(visits.map(\.id))
            if dashboard?.member.scope == member.scope { select(primary) }
            await loadFamily()
        } catch { familyError = "Could not delete the profile." }
    }

    func saveVisit(_ visit: Appointment) async throws {
        guard let dashboard, dashboard.member.scope == visit.scope else { throw MediFileError.profileUnavailable }
        let attempt = generation
        let database = activeStore
        try await database.save(visit)
        reminders.cancel([visit.id])
        if visit.reminderMinutes != nil {
            do {
                guard attempt == generation else { throw CancellationError() }
                try await reminders.schedule(visit)
                if attempt != generation { reminders.cancel([visit.id]) }
            } catch {
                var unscheduled = visit
                unscheduled.reminderMinutes = nil
                try await database.save(unscheduled)
                familyError = "Appointment saved without a reminder. Check notification permissions and the reminder time."
            }
        }
        await dashboard.refresh()
    }

    func updateFollowUp(_ visit: Appointment) async throws {
        guard let dashboard, dashboard.member.scope == visit.scope else { throw MediFileError.profileUnavailable }
        try await activeStore.save(visit)
        await dashboard.refresh()
    }

    func removeVisit(_ visit: Appointment) async throws {
        guard let dashboard, dashboard.member.scope == visit.scope else { throw MediFileError.profileUnavailable }
        try await activeStore.delete(.visit(visit.id), for: visit.scope)
        reminders.cancel([visit.id])
        await dashboard.refresh()
    }

    func signOut() {
        restoredReminders = false
        reminders.clearSession()
        lock()
        resumeScope = nil
        route = nil
        WidgetSummary.clear()
        do {
            if !isDemo {
                try accounts.signOut()
                try vault.clear()
            }
            isDemo = false
            phase = .signedOut
        } catch {
            message = "The saved session could not be removed. Please retry signing out."
        }
    }
}
