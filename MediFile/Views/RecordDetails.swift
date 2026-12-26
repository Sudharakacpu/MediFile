import SwiftUI

/// Resolve the current value by identity so an edit immediately updates this screen.
struct RecordDetails: View {
    let id: UUID
    @Environment(DashboardModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var exporting = false
    @State private var deleting = false
    @State private var failed = false

    var body: some View {
        Group {
            if case let .ready(history) = model.state,
               let record = history.records.first(where: { $0.id == id }) {
                List {
                    Section {
                        Text(verbatim: record.title).font(.title2.bold())
                        Label { Text(record.category.title) } icon: { Image(systemName: record.category.symbol) }
                        Text(record.date, style: .date)
                        RecordPinButton(record: record)
                    }
                    if !record.tags.isEmpty {
                        Section("Tags") { Text(verbatim: record.tags) }
                    }
                    Section("Attachment") {
                        if record.fileDigest != nil {
                            NavigationLink {
                                StoredDocument(id: id)
                            } label: {
                                Label("View document", systemImage: "paperclip")
                            }
                        } else {
                            Text("No attachment").foregroundStyle(.secondary)
                        }
                    }
                    if !record.verifiedText.isEmpty {
                        Section("Notes and verified text") {
                            Text(verbatim: record.verifiedText).textSelection(.enabled)
                        }
                    }
                    Section {
                        Button("Export PDF", systemImage: "square.and.arrow.up") { exporting = true }
                            .sheet(isPresented: $exporting) { ReportBuilder(records: [record]) }
                        Button("Delete record", role: .destructive) { confirming = true }
                    }
                }
                .toolbar {
                    NavigationLink("Edit") { RecordEditor(record: record) }
                }
            } else {
                ContentUnavailableView("Record unavailable", systemImage: "doc")
            }
        }
        .mediBackdrop(.blue)
        .navigationTitle("Record details")
        .disabled(deleting)
        .confirmationDialog("Delete this record and its attachment?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete permanently", role: .destructive) {
                Task {
                    deleting = true
                    defer { deleting = false }
                    do {
                        try await model.remove(id)
                        dismiss()
                    } catch {
                        failed = true
                    }
                }
            }
        } message: {
            Text("This cannot be undone.")
        }
        .alert("Unable to delete record", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }
}

private struct StoredDocument: View {
    let id: UUID
    @Environment(DashboardModel.self) private var model
    @State private var data: Data?
    @State private var failed = false

    var body: some View {
        Group {
            if let data {
                DocumentPreview(data: data)
            } else if failed {
                ContentUnavailableView("Document unavailable", systemImage: "doc")
            } else {
                ProgressView("Opening document…")
            }
        }
        .task(id: id) {
            do { data = try await model.attachment(id) }
            catch { failed = true }
        }
    }
}

private struct RecordPinButton: View {
    let record: MedicalRecord
    @Environment(DashboardModel.self) private var model
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        Button {
            saving = true
            Task {
                defer { saving = false }
                do { try await model.togglePin(record) }
                catch { failed = true }
            }
        } label: {
            if record.isPinned {
                Label("Unpin record", systemImage: "pin.slash")
            } else {
                Label("Pin to top", systemImage: "pin")
            }
        }
        .disabled(saving)
        .sensoryFeedback(.selection, trigger: record.isPinned)
        .alert("Could not update pin", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        }
    }
}
