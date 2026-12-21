import Foundation
import UserNotifications

protocol VisitReminding {
    func schedule(_ visit: Appointment) async throws
    func cancel(_ ids: [UUID])
    func clearSession()
}

/// Notification content deliberately omits names, locations, and medical notes.
struct VisitReminders: VisitReminding {
    private let center = UNUserNotificationCenter.current()

    func schedule(_ visit: Appointment) async throws {
        guard let date = visit.reminderDate, date > .now else { throw MediFileError.invalidInput }
        guard try await center.requestAuthorization(options: [.alert, .sound]) else {
            throw AccessError.permissionDenied
        }
        try Task.checkCancellation()
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Upcoming appointment")
        content.body = String(localized: "Open MediFile for details.")
        content.sound = .default
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let components = calendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: visit.id.uuidString, content: content, trigger: trigger))
    }

    func cancel(_ ids: [UUID]) {
        center.removePendingNotificationRequests(withIdentifiers: ids.map(\.uuidString))
        center.removeDeliveredNotifications(withIdentifiers: ids.map(\.uuidString))
    }

    func clearSession() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    private enum AccessError: Error { case permissionDenied }
}

extension Appointment {
    var reminderDate: Date? {
        reminderMinutes.map { date.addingTimeInterval(-Double($0) * 60) }
    }
}
