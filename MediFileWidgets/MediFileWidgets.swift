import SwiftUI
import WidgetKit

struct ScheduleEntry: TimelineEntry {
    let date: Date
    let nextDay: Date?
    let pending: Int?
}

struct ScheduleProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScheduleEntry {
        ScheduleEntry(date: .now, nextDay: .now, pending: 2)
    }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now))
    }

    private func entry(at date: Date) -> ScheduleEntry {
        let shared = UserDefaults(suiteName: "group.com.sudharakaa.MediFile")
        let snapshot = shared?.dictionary(forKey: "schedule.v1")
        let start = Calendar.current.startOfDay(for: date)
        let next = (snapshot?["days"] as? [Date])?.first { $0 >= start }
        return ScheduleEntry(date: date, nextDay: next, pending: snapshot?["pending"] as? Int)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleEntry>) -> Void) {
        let calendar = Calendar.current
        let now = Date.now
        let midnight = calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86400)
        completion(Timeline(entries: [entry(at: now)], policy: .after(midnight)))
    }
}

struct ScheduleCard: View {
    let entry: ScheduleEntry
    let followUps: Bool
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(followUps ? "Follow-ups" : "Appointments", systemImage: followUps ? "flag.fill" : "calendar")
                .font(.caption.bold())
            if let pending = entry.pending {
                if followUps {
                    Text("\(pending) pending").font(.headline).privacySensitive()
                } else if let day = entry.nextDay {
                    Text(day, format: .dateTime.weekday().month().day())
                        .font(.headline).privacySensitive()
                } else {
                    Text("None scheduled").font(.headline)
                }
            } else {
                Text("Open MediFile").font(.headline)
            }
            if family != .accessoryRectangular {
                Spacer(minLength: 0)
                Label("MediFile", systemImage: "folder.fill").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { Color.teal.opacity(0.12) }
        .widgetURL(URL(string: followUps ? "medifile://followups" : "medifile://appointments"))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the appointment list in MediFile.")
    }
}

struct MediFileWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MediFileAppointments", provider: ScheduleProvider()) { entry in
            ScheduleCard(entry: entry, followUps: false)
        }
        .configurationDisplayName("Appointments")
        .description("See the next scheduled day without personal details.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct FollowUpWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MediFileFollowUps", provider: ScheduleProvider()) { entry in
            ScheduleCard(entry: entry, followUps: true)
        }
        .configurationDisplayName("Follow-ups")
        .description("Check the number of pending follow-ups.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

#Preview(as: .systemSmall) {
    MediFileWidgets()
} timeline: {
    ScheduleEntry(date: .now, nextDay: .now, pending: 2)
}
