import Foundation
import HealthKit

/// Reads only the medication types requested by the user.
nonisolated struct HealthKitService: HealthKitServiceProtocol {
    private let store = HKHealthStore()
    let isDemo = false

    func isAvailable() -> Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestAuthorization() async throws {
        guard isAvailable() else { throw MedicationReadError.unavailable }
        try await store.requestAuthorization(toShare: [], read: [
            HKObjectType.userAnnotatedMedicationType(),
            HKObjectType.medicationDoseEventType()
        ])
    }

    /// The query can call back repeatedly, including a final callback with no item.
    func fetchMedications() async throws -> [HealthMedication] {
        guard isAvailable() else { throw MedicationReadError.unavailable }
        try Task.checkCancellation()
        let (stream, continuation) = AsyncThrowingStream<HealthMedication, Error>.makeStream()
        let query = HKUserAnnotatedMedicationQuery(predicate: nil, limit: HKObjectQueryNoLimit) {
            _, item, done, error in
            do {
                if let error { throw error }
                if let item {
                    continuation.yield(HealthMedication(
                        conceptData: try Self.archive(item.medication.identifier),
                        name: item.nickname ?? item.medication.displayText,
                        isArchived: item.isArchived,
                        hasSchedule: item.hasSchedule
                    ))
                }
                if done { continuation.finish() }
            } catch {
                continuation.finish(throwing: error)
            }
        }
        store.execute(query)
        defer { store.stop(query) }
        var medications: [HealthMedication] = []
        for try await item in stream {
            medications.append(item)
        }
        try Task.checkCancellation()
        return medications
    }

    func fetchDoseEvents(in interval: DateInterval) async throws -> [HealthDoseEvent] {
        guard isAvailable() else { throw MedicationReadError.unavailable }
        let predicate = HKQuery.predicateForSamples(
            withStart: interval.start, end: interval.end, options: .strictStartDate
        )
        let query = HKSampleQueryDescriptor(
            predicates: [.sample(type: HKObjectType.medicationDoseEventType(), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        let samples = try await query.result(for: store)
        return try samples.compactMap { $0 as? HKMedicationDoseEvent }.filter { $0.startDate < interval.end }.map { sample in
            HealthDoseEvent(
                id: sample.uuid,
                conceptData: try Self.archive(sample.medicationConceptIdentifier),
                sampleDate: sample.startDate,
                scheduledAt: sample.scheduledDate,
                scheduledQuantity: sample.scheduledDoseQuantity,
                actualQuantity: sample.doseQuantity,
                unit: sample.unit.unitString,
                status: Self.status(sample.logStatus)
            )
        }
    }

    private static func archive(_ id: HKHealthConceptIdentifier) throws -> Data {
        try NSKeyedArchiver.archivedData(withRootObject: id, requiringSecureCoding: true)
    }

    private static func status(_ value: HKMedicationDoseEvent.LogStatus) -> HealthDoseEvent.Status {
        switch value {
        case .taken: .taken
        case .skipped: .skipped
        case .snoozed: .snoozed
        case .notLogged: .notLogged
        case .notInteracted: .notInteracted
        case .notificationNotSent: .notificationNotSent
        @unknown default: .unknown
        }
    }
}
