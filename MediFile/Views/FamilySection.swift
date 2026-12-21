import SwiftUI

struct FamilySection: View {
    @Environment(AccessModel.self) private var access
    @State private var editing: FamilyMember?
    @State private var removing: FamilyMember?
    @State private var showingEditor = false
    @State private var name = ""

    var body: some View {
        Section {
            ForEach(access.family) { member in
                HStack {
                    Button {
                        access.select(member)
                    } label: {
                        Label {
                            VStack(alignment: .leading) {
                                Text(verbatim: member.name)
                                Text(member.isDependent ? "Local profile" : "Primary profile")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: member.id == access.dashboard?.member.id ? "checkmark.circle.fill" : "person.circle")
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityValue(member.id == access.dashboard?.member.id ? "Active" : "Inactive")
                    .accessibilityHint("Switches medical records and appointments to this profile.")
                    Menu {
                        Button("Rename", systemImage: "pencil") {
                            name = member.name
                            editing = member
                            showingEditor = true
                        }
                        if member.isDependent {
                            Button("Delete profile", systemImage: "trash", role: .destructive) { removing = member }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Manage \(member.name)")
                }
            }
            Button("Add family member", systemImage: "person.badge.plus") {
                editing = nil
                name = ""
                showingEditor = true
            }
        } header: {
            Text("Family profiles")
        } footer: {
            Text(access.isDemo ? "Use fictional names only. All demo profiles are accessible without signing in." : "Additional profiles stay on this device. Anyone who unlocks this account can switch between them.")
        }
        .alert(editing == nil ? "Add family member" : "Rename profile", isPresented: $showingEditor) {
            TextField("Display name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let original = editing
                let value = name
                Task { await access.saveProfile(original, name: value) }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .confirmationDialog("Delete family profile?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { member in
            Button("Delete permanently", role: .destructive) {
                Task { await access.removeProfile(member) }
            }
        } message: { member in
            Text("This removes all records, attachments, appointments and reminders for \(member.name). This cannot be undone.")
        }
    }
}
