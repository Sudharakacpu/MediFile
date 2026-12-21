import Foundation

/// Offline fixtures with a controllable clock and stable IDs across repeated reads.
nonisolated struct MockHealthKitService: HealthKitServiceProtocol {
    enum Scenario { case sample, empty, unavailable, authorizationError, queryError }

    let scenario: Scenario
    let referenceDate: Date
    let isDemo = true
    private let concept = Data("demo-a".utf8)

    init(scenario: Scenario = .sample, referenceDate: Date = .now) {
        self.scenario = scenario
        self.referenceDate = referenceDate
    }

    func isAvailable() -> Bool { scenario != .unavailable }

    func requestAuthorization() async throws {
        guard isAvailable() else { throw MedicationReadError.unavailable }
        if scenario == .authorizationError { throw MedicationReadError.simulatedFailure }
    }

    private func checkQuery() async throws {
        try Task.checkCancellation()
        try await requestAuthorization()
        if scenario == .queryError { throw MedicationReadError.simulatedFailure }
    }

    func fetchMedications() async throws -> [HealthMedication] {
        try await checkQuery()
        guard scenario != .empty else { return [] }
        return [HealthMedication(conceptData: concept, name: "Demo A", isArchived: false, hasSchedule: true)]
    }

    func fetchDoseEvents(in interval: DateInterval) async throws -> [HealthDoseEvent] {
        try await checkQuery()
        guard scenario != .empty else { return [] }
        let statuses: [HealthDoseEvent.Status] = [.taken, .skipped, .snoozed]
        return statuses.enumerated().compactMap { index, status in
            let date = referenceDate.addingTimeInterval(-3600 - Double(index) * 86400)
            guard date >= interval.start, date < interval.end,
                  let id = UUID(uuidString: "00000000-0000-4000-8000-00000000000\(index)") else { return nil }
            return HealthDoseEvent(
                id: id, conceptData: concept, sampleDate: date, scheduledAt: date,
                scheduledQuantity: 1, actualQuantity: status == .taken ? 1 : nil,
                unit: "count", status: status
            )
        }
    }
}
