import Foundation
import WidgetKit

/// The extension receives only calendar days and a count. Never share the Core Data store.
enum WidgetSummary {
    static let group = "group.com.sudharakaa.MediFile"
    static let key = "schedule.v1"

    static func snapshot(_ visits: [Appointment], now: Date = .now, calendar: Calendar = .current) -> [String: Any] {
        let days = visits.filter { $0.date >= now }.map { calendar.startOfDay(for: $0.date) }.sorted()
        return ["days": Array(days.prefix(32)), "pending": visits.filter(\.needsFollowUp).count]
    }

    static func publish(_ visits: [Appointment]) {
        guard let shared = UserDefaults(suiteName: group) else { return }
        shared.set(snapshot(visits), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        UserDefaults(suiteName: group)?.removeObject(forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Whitelist destinations. Links never select a patient or bypass authentication.
struct WidgetRoute: Equatable {
    let followUps: Bool
    let token = UUID()

    init?(_ url: URL) {
        guard url.scheme == "medifile", url.path.isEmpty, url.query == nil,
              url.fragment == nil, url.user == nil, url.port == nil else { return nil }
        switch url.host {
        case "appointments": followUps = false
        case "followups": followUps = true
        default: return nil
        }
    }
}
