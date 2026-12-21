import Foundation

/// A profile-scoped read boundary shared by the dashboard and history views.
protocol HistoryRepository: Sendable {
    func history(for scope: ProfileScope) async throws -> MedicalHistory
}

/// Attachments are loaded on demand, keeping timeline snapshots lightweight.
nonisolated protocol RecordRepository: HistoryRepository {
    func save(_ record: MedicalRecord, file: Data?) async throws
    func attachment(for id: UUID, scope: ProfileScope) async throws -> Data
    func setPinned(_ pinned: Bool, id: UUID, scope: ProfileScope) async throws
    func removeRecord(_ id: UUID, scope: ProfileScope) async throws
}

enum MediFileError: Error {
    case profileUnavailable, invalidInput, corruptStore, duplicateFile, itemUnavailable
}

/// Synthetic content only. This repository never opens a file or network connection.
struct SampleHistoryRepository: HistoryRepository {
    let member: FamilyMember
    let referenceDate: Date

    func history(for scope: ProfileScope) async throws -> MedicalHistory {
        guard scope == member.scope else { throw MediFileError.profileUnavailable }
        let calendar = Calendar.current
        let records = [("Laboratory report", RecordCategory.laboratory),
                       ("Consultation notes", .consultation),
                       ("Prescription", .prescription)].enumerated().map { index, item in
            MedicalRecord(id: UUID(), scope: scope, title: item.0, category: item.1,
                          date: calendar.date(byAdding: .day, value: -index * 5, to: referenceDate) ?? referenceDate)
        }
        let visit = Appointment(id: UUID(), scope: scope, doctor: "Dr. Avery",
                                hospital: "Lakeview Clinic",
                                date: calendar.date(byAdding: .day, value: 2, to: referenceDate) ?? referenceDate,
                                notes: "")
        return MedicalHistory(records: records, appointments: [visit])
    }
}
