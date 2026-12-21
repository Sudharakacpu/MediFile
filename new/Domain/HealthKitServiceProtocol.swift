import Foundation

/// Read access only. Authorization completion does not imply access to any records.
nonisolated protocol HealthKitServiceProtocol: Sendable {
    var isDemo: Bool { get }
    func isAvailable() -> Bool
    func requestAuthorization() async throws
    func fetchMedications() async throws -> [HealthMedication]
    /// Filters by sample start time, including the start and excluding the end.
    func fetchDoseEvents(in interval: DateInterval) async throws -> [HealthDoseEvent]
}

nonisolated enum MedicationReadError: Error {
    case unavailable, simulatedFailure
}

/// Archived concept identifiers are opaque. Decode before comparing across imports.
nonisolated struct HealthMedication: Sendable {
    let conceptData: Data
    let name: String
    let isArchived: Bool
    let hasSchedule: Bool
}

/// Retains HealthKit's distinct unresolved states for later adherence calculations.
nonisolated struct HealthDoseEvent: Identifiable, Sendable {
    enum Status: Sendable {
        case taken, skipped, snoozed, notLogged, notInteracted, notificationNotSent, unknown
    }

    let id: UUID
    let conceptData: Data
    let sampleDate: Date
    let scheduledAt: Date?
    let scheduledQuantity: Double?
    let actualQuantity: Double?
    let unit: String
    let status: Status
}
