import SwiftUI

struct VisitEditor: View {
    @Environment(AccessModel.self) private var access
    @Environment(DashboardModel.self) private var dashboard
    @Environment(\.dismiss) private var dismiss
    private let original: Appointment?
    @State private var doctor: String
    @State private var hospital: String
    @State private var date: Date
    @State private var notes: String
    @State private var minutes: Int?
    @State private var followUp: Bool
    @State private var busy = false
    @State private var failed = false

    init(visit: Appointment? = nil, suggestedDate: Date? = nil) {
        original = visit
        _doctor = State(initialValue: visit?.doctor ?? "")
        _hospital = State(initialValue: visit?.hospital ?? "")
        _date = State(initialValue: visit?.date ?? suggestedDate ?? Date.now.addingTimeInterval(3600))
        _notes = State(initialValue: visit?.notes ?? "")
        _followUp = State(initialValue: visit?.needsFollowUp ?? false)
        _minutes = State(initialValue: (visit?.reminderDate ?? .distantPast) > .now ? visit?.reminderMinutes : nil)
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
                TextField("Hospital or clinic", text: $hospital)
                DatePicker("Date and time", selection: $date)
            } header: {
                Text("Appointment details")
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
        .navigationTitle(original == nil ? "New appointment" : "Edit appointment")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
                    .disabled(busy || invalidReminder || doctor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .disabled(busy)
        .navigationBarBackButtonHidden(busy)
        .alert("Appointment could not be saved", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func save() async {
        guard !busy, !invalidReminder else { return }
        busy = true
        defer { busy = false }
        let visit = Appointment(id: original?.id ?? UUID(), scope: dashboard.member.scope,
                                doctor: doctor.trimmingCharacters(in: .whitespacesAndNewlines),
                                hospital: hospital, date: date, notes: notes,
                                reminderMinutes: minutes, needsFollowUp: followUp)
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
