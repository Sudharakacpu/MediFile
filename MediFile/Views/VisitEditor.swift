import SwiftUI

struct VisitEditor: View {
    @Environment(AccessModel.self) private var access
    @Environment(DashboardModel.self) private var dashboard
    @Environment(\.dismiss) private var dismiss
    private let original: Appointment?
    private let source: Appointment?
    private let anchor: Date
    @State private var doctor: String
    @State private var hospital: String
    @State private var destination: HospitalPin?
    @State private var choosingPlace = false
    @State private var date: Date
    @State private var notes: String
    @State private var minutes: Int?
    @State private var followUp: Bool
    @State private var busy = false
    @State private var failed = false

    init(visit: Appointment? = nil, suggestedDate: Date? = nil, followUpFor source: Appointment? = nil) {
        self.source = source
        let base = max(source?.date ?? .now, Date.now)
        anchor = base
        let next = source.flatMap { _ in Calendar.current.date(byAdding: .day, value: 7, to: base) }
        original = visit
        _destination = State(initialValue: (visit ?? source)?.destination)
        _doctor = State(initialValue: visit?.doctor ?? source?.doctor ?? "")
        _hospital = State(initialValue: visit?.hospital ?? source?.hospital ?? "")
        _date = State(initialValue: visit?.date ?? suggestedDate ?? next ?? Date.now.addingTimeInterval(3600))
        _notes = State(initialValue: visit?.notes ?? "")
        _followUp = State(initialValue: visit?.needsFollowUp ?? false)
        _minutes = State(initialValue: (visit?.reminderDate ?? .distantPast) > .now ? visit?.reminderMinutes : nil)
    }

    private var invalidFollowUp: Bool {
        guard let source else { return false }
        return date <= max(source.date, Date.now) || source.scope != dashboard.member.scope
    }

    private var invalidReminder: Bool {
        guard let minutes else { return false }
        return date.addingTimeInterval(-Double(minutes) * 60) <= .now
    }

    var body: some View {
        Form {
            Section {
                Text(verbatim: dashboard.member.name)
                TextField("Doctor name", text: $doctor)
                TextField("Hospital or clinic", text: Binding(
                    get: { hospital },
                    set: { hospital = $0; destination = nil }
                ))
                Button(destination == nil ? "Choose hospital on map" : "Change hospital location",
                       systemImage: "map") { choosingPlace = true }
                    .sheet(isPresented: $choosingPlace) {
                        HospitalPicker(name: hospital, pin: destination) { name, pin in
                            hospital = name
                            destination = pin
                        }
                    }
                if let destination {
                    HospitalLocation(name: hospital, pin: destination)
                    Button("Remove location", role: .destructive) { self.destination = nil }
                }
                if source != nil {
                    Menu("Choose interval", systemImage: "calendar.badge.clock") {
                        Button("1 week") { setInterval(.day, 7) }
                        Button("2 weeks") { setInterval(.day, 14) }
                        Button("1 month") { setInterval(.month, 1) }
                        Button("3 months") { setInterval(.month, 3) }
                    }
                }
                DatePicker("Date and time", selection: $date)
                if invalidFollowUp {
                    Label("Choose a future time after the original visit.", systemImage: "exclamationmark.triangle")
                }
            } header: {
                Text("Appointment details")
            } footer: {
                if source != nil {
                    Text("Intervals start from today or the original visit, whichever is later. Saving creates a separate appointment and leaves the original follow-up status unchanged.")
                }
            }
            Section {
                Picker("Reminder", selection: $minutes) {
                    Text("None").tag(nil as Int?)
                    Text("At appointment time").tag(Optional(0))
                    Text("15 minutes before").tag(Optional(15))
                    Text("1 hour before").tag(Optional(60))
                    Text("24 hours before").tag(Optional(1440))
                }
                if invalidReminder {
                    Label("Choose a reminder time in the future.", systemImage: "exclamationmark.triangle")
                }
                Toggle("Needs follow-up", isOn: $followUp)
            } footer: {
                Text("Reminders hide medical details. Follow-ups stay on your list until you mark them complete.")
            }
            Section("Notes") {
                TextField("Appointment notes", text: $notes, axis: .vertical).lineLimit(4...12)
            }
            if busy { ProgressView("Saving…") }
        }
        .mediBackdrop(.indigo)
        .navigationTitle(source != nil ? "Schedule follow-up" : (original == nil ? "New appointment" : "Edit appointment"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
                    .disabled(busy || invalidFollowUp || invalidReminder || doctor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .disabled(busy)
        .navigationBarBackButtonHidden(busy)
        .alert("Appointment could not be saved", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func setInterval(_ unit: Calendar.Component, _ value: Int) {
        if let result = Calendar.current.date(byAdding: unit, value: value, to: anchor) {
            date = result
        }
    }

    private func save() async {
        guard !busy, !invalidFollowUp, !invalidReminder else { return }
        busy = true
        defer { busy = false }
        let visit = Appointment(id: original?.id ?? UUID(), scope: dashboard.member.scope,
                                doctor: doctor.trimmingCharacters(in: .whitespacesAndNewlines),
                                hospital: hospital, date: date, notes: notes,
                                reminderMinutes: minutes, needsFollowUp: followUp, destination: destination)
        do {
            try await access.saveVisit(visit)
            dismiss()
        } catch { failed = true }
    }
}

#Preview {
    NavigationStack { VisitEditor() }
        .environment(AccessModel())
        .environment(DashboardModel.demo())
}
