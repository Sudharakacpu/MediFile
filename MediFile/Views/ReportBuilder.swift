import SwiftUI
import UniformTypeIdentifiers

private struct SharedReport: Transferable, Identifiable {
    let id = UUID()
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName("MediFile.pdf")
    }
}

/// Limit the report to the records passed by the current filtered timeline.
struct ReportBuilder: View {
    let records: [MedicalRecord]
    @Environment(DashboardModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var ids: Set<UUID>
    @State private var notes = false
    @State private var originals = false
    @State private var busy = false
    @State private var failed = false
    @State private var report: SharedReport?

    init(records: [MedicalRecord]) {
        self.records = records
        _ids = State(initialValue: records.count == 1 ? Set(records.map(\.id)) : [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Notes and verified text", isOn: $notes)
                    Toggle("Original attachments", isOn: $originals)
                        .disabled(!records.contains { ids.contains($0.id) && $0.fileDigest != nil })
                } header: {
                    Text("Include in PDF")
                } footer: {
                    Text("Titles, categories and dates are included. Attachments may contain personal details and metadata. The combined attachment limit is 32 MiB.")
                }
                Section("Records") {
                    if records.count > 1 {
                        Button(ids.count == records.count ? "Clear selection" : "Select all shown") {
                            ids = ids.count == records.count ? [] : Set(records.map(\.id))
                        }
                    }
                    ForEach(records) { record in
                        Button {
                            if !ids.insert(record.id).inserted { ids.remove(record.id) }
                        } label: {
                            HStack {
                                Image(systemName: ids.contains(record.id) ? "checkmark.circle.fill" : "circle")
                                RecordRow(record: record).foregroundStyle(.primary)
                            }
                        }
                        .accessibilityAddTraits(ids.contains(record.id) ? .isSelected : [])
                    }
                }
            }
            .disabled(busy)
            .navigationTitle("Medical history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() }
                    else {
                        Button("Preview PDF") { Task { await prepare() } }
                            .disabled(ids.isEmpty)
                    }
                }
            }
            .sheet(item: $report) { item in
                NavigationStack {
                    DocumentPreview(data: item.data)
                        .navigationTitle("Review PDF")
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Back") { report = nil }
                            }
                            ToolbarItem(placement: .primaryAction) {
                                ShareLink(item: item, preview: SharePreview("MediFile PDF")) {
                                    Label("Share PDF", systemImage: "square.and.arrow.up")
                                }
                            }
                        }
                }
            }
            .alert("Could not create PDF", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try selecting fewer records or turning off original attachments.")
            }
        }
    }

    private func prepare() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let scope = model.member.scope
            var files = [Data]()
            var entries = [(MedicalRecord, String)]()
            var total = 0
            for record in records where ids.contains(record.id) {
                guard record.scope == scope else { throw MediFileError.invalidInput }
                var lines = [record.title, record.date.formatted(date: .long, time: .omitted),
                             String(localized: record.category.title)]
                if notes { lines.append(record.verifiedText) }
                if originals && record.fileDigest != nil {
                    let file = try await model.attachment(record.id)
                    total += file.count
                    guard total <= 32 * 1024 * 1024 else { throw MediFileError.invalidInput }
                    files.append(file)
                    lines.append(String(localized: "Attachment \(files.count)"))
                }
                entries.append((record, lines.joined(separator: "\n")))
            }
            let data = try await Task.detached(priority: .userInitiated) { [entries, files] in
                try HistoryPDF.render(scope: scope, entries: entries, files: files)
            }.value
            report = SharedReport(data: data)
        } catch { failed = true }
    }
}
