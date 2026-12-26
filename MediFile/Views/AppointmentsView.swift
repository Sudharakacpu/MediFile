import SwiftUI

struct AppointmentsView: View {
    let visits: [Appointment]
    var followUpsOnly = false

    @Environment(\.calendar) private var calendar
    @State private var selectedDay = Date.now
    @State private var showingCalendar = false
    @State private var query = ""

    private var suggestedDate: Date? {
        guard showingCalendar && !followUpsOnly else { return nil }
        let nextHour = Date.now.addingTimeInterval(3600)
        if calendar.isDate(selectedDay, inSameDayAs: nextHour) { return nextHour }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDay)
    }

    private enum Filter { case upcoming, past, pending }
    @State private var filter = Filter.upcoming
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let now = Date.now
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let ordered = visits.filter {
            term.isEmpty || $0.doctor.localizedStandardContains(term)
                || $0.hospital.localizedStandardContains(term)
        }.sorted { $0.date < $1.date }
        let pending = ordered.filter(\.needsFollowUp)
        List {
            if followUpsOnly {
                Section("Pending follow-ups") { rows(pending) }
                NavigationLink("View all appointments") { AppointmentsView(visits: visits) }
            } else if showingCalendar {
                let day = calendar.startOfDay(for: selectedDay)
                let earlier = ordered.last { $0.date < day }
                let later = ordered.first { $0.date > day && !calendar.isDate($0.date, inSameDayAs: day) }
                Section {
                    DatePicker("Appointment date", selection: $selectedDay, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .listRowInsets(EdgeInsets())
                    HStack {
                        Button {
                            if let earlier { selectedDay = earlier.date }
                        } label: {
                            Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                        }
                        .disabled(earlier == nil)
                        .accessibilityLabel("Previous day with appointments")
                        Spacer()
                        Button("Today") { selectedDay = .now }
                        Spacer()
                        Button {
                            if let later { selectedDay = later.date }
                        } label: {
                            Image(systemName: "chevron.forward").frame(width: 44, height: 44)
                        }
                        .disabled(later == nil)
                        .accessibilityLabel("Next day with appointments")
                    }
                    .buttonStyle(.borderless)
                }
                Section {
                    rows(ordered.filter { calendar.isDate($0.date, inSameDayAs: day) })
                } header: {
                    Text(day, format: .dateTime.weekday().month().day().year())
                }
            } else {
                Group {
                    if size.isAccessibilitySize { filters.pickerStyle(.menu) }
                    else { filters.pickerStyle(.segmented) }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .sensoryFeedback(.selection, trigger: filter)
                switch filter {
                case .upcoming:
                    Section("Upcoming visits") { rows(ordered.filter { $0.date >= now }) }
                case .past:
                    Section("Previous visits") { rows(ordered.reversed().filter { $0.date < now }) }
                case .pending:
                    Section("Pending follow-ups") { rows(pending) }
                }
            }
        }
        .searchable(text: $query, prompt: "Search doctors and hospitals")
        .mediBackdrop(.indigo)
        .navigationTitle(followUpsOnly ? "Follow-ups" : "Appointments")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !followUpsOnly {
                    Button {
                        showingCalendar.toggle()
                    } label: {
                        if showingCalendar {
                            Label("Show list", systemImage: "list.bullet")
                        } else {
                            Label("Show calendar", systemImage: "calendar")
                        }
                    }
                }
                NavigationLink { VisitEditor(suggestedDate: suggestedDate) } label: {
                    Label("Add appointment", systemImage: "plus")
                }
            }
        }
    }

    private var filters: some View {
        Picker("Show visits", selection: $filter) {
            Text("Upcoming").tag(Filter.upcoming)
            Text("Past").tag(Filter.past)
            Text("Follow-ups").tag(Filter.pending)
        }
    }

    @ViewBuilder
    private func rows(_ items: [Appointment]) -> some View {
        if items.isEmpty {
            if query.isEmpty {
                Text("No appointments").foregroundStyle(.secondary)
            } else {
                Text("No matching appointments").foregroundStyle(.secondary)
                Button("Clear search") { query = "" }
            }
        }
        ForEach(items) { visit in
            NavigationLink { VisitDetails(visit: visit) } label: { VisitRow(visit: visit) }
        }
    }
}

struct VisitRow: View {
    let visit: Appointment

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(visit.date, format: .dateTime.month(.abbreviated)).font(.caption.bold())
                Text(visit.date, format: .dateTime.day()).font(.title2.bold())
            }
            .padding(10)
            .foregroundStyle(MediStyle.accent)
            .background(MediStyle.accent.opacity(0.12), in: .rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: visit.doctor).font(.headline)
                Text(verbatim: visit.hospital)
                Text(visit.date, format: .dateTime.weekday().year().hour().minute())
                    .foregroundStyle(.secondary)
                if visit.needsFollowUp { Label("Follow-up due", systemImage: "flag") }
                if visit.reminderDate.map({ $0 > .now }) == true {
                    Label("Reminder set", systemImage: "bell")
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct VisitDetails: View {
    let visit: Appointment
    @Environment(AccessModel.self) private var access
    @Environment(DashboardModel.self) private var dashboard
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var busy = false

    var body: some View {
        Group {
            if case let .ready(history) = dashboard.state,
               let current = history.appointments.first(where: { $0.id == visit.id }) {
                List {
                    VisitRow(visit: current)
                    if let pin = current.destination {
                        HospitalLocation(name: current.hospital, pin: pin)
                        TravelEstimate(pin: pin, appointment: current.date)
                            .id([pin.latitude, pin.longitude])
                    }
                    if let date = current.reminderDate {
                        Section("Reminder time") {
                            Text(date, format: .dateTime.year().month().day().hour().minute())
                        }
                    }
                    Section("Notes") {
                        if current.notes.isEmpty { Text("No notes") }
                        else { Text(verbatim: current.notes) }
                    }
                    NavigationLink {
                        VisitEditor(followUpFor: current)
                    } label: {
                        Label("Schedule follow-up", systemImage: "calendar.badge.plus")
                    }
                    .accessibilityHint("Starts a new appointment with the same doctor and hospital.")
                    Button(current.needsFollowUp ? "Complete follow-up" : "Mark for follow-up") {
                        var changed = current
                        changed.needsFollowUp.toggle()
                        Task {
                            busy = true
                            defer { busy = false }
                            do { try await access.updateFollowUp(changed) }
                            catch { access.familyError = "Unable to update the follow-up." }
                        }
                    }
                    Button("Delete appointment", role: .destructive) { confirming = true }
                }
                .toolbar { NavigationLink("Edit") { VisitEditor(visit: current) } }
                .confirmationDialog("Delete appointment and reminder?", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        Task {
                            busy = true
                            defer { busy = false }
                            do {
                                try await access.removeVisit(current)
                                dismiss()
                            } catch { access.familyError = "Unable to delete the appointment." }
                        }
                    }
                }
            }
        }
        .disabled(busy)
        .mediBackdrop(.indigo)
        .navigationTitle("Appointment")
    }
}
