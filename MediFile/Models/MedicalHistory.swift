import Foundation

nonisolated struct ProfileScope: Hashable, Sendable {
    let accountID: String
    let profileID: UUID
}

nonisolated struct FamilyMember: Identifiable, Sendable {
    let scope: ProfileScope
    let name: String
    var id: UUID { scope.profileID }
    var isDependent = false
    var photo: Data? = nil
}

nonisolated enum RecordCategory: String, CaseIterable, Sendable {
    case prescription, laboratory, consultation, certificate, other
}

nonisolated struct MedicalRecord: Identifiable, Sendable {
    let id: UUID
    let scope: ProfileScope
    let title: String
    let category: RecordCategory
    let date: Date
    var verifiedText: String = ""
    var fileDigest: Data?
    var tags: String = ""
    var isPinned = false
}

nonisolated struct Appointment: Identifiable, Sendable, Equatable {
    let id: UUID
    let scope: ProfileScope
    let doctor: String
    let hospital: String
    let date: Date
    let notes: String
    var reminderMinutes: Int?
    var needsFollowUp = false
    var destination: HospitalPin?
}

nonisolated struct HospitalPin: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let address: String?
}

nonisolated struct MedicalHistory: Sendable {
    let records: [MedicalRecord]
    let appointments: [Appointment]
}
