import SwiftUI

struct RecordsView: View {
    let records: [MedicalRecord]
    @Binding var category: RecordCategory?
    var selection: Binding<UUID?>? = nil
    @State private var query = ""
    @State private var adding = false
    @State private var exporting = false

    private var matches: [MedicalRecord] {
        records.filter {
            (category == nil || category == $0.category)
                && (query.isEmpty || $0.title.localizedStandardContains(query) || $0.verifiedText.localizedStandardContains(query) || $0.tags.localizedStandardContains(query))
        }.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            CategoryStrip(selection: $category)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            Section("Medical timeline") {
                if matches.isEmpty {
                    ContentUnavailableView {
                        Label("No matching records", systemImage: "folder")
                    } actions: {
                        Button("Clear filters") {
                            category = nil
                            query = ""
                        }
                    }
                }
                ForEach(matches) { record in
                    if let selection {
                        Button {
                            selection.wrappedValue = record.id
                        } label: {
                            RecordRow(record: record)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(selection.wrappedValue == record.id ? .isSelected : [])
                        .listRowBackground(selection.wrappedValue == record.id ? MediStyle.accent.opacity(0.15) : Color(uiColor: .secondarySystemGroupedBackground))
                    } else {
                        RecordLink(record: record)
                    }
                }
            }
        }
        .onChange(of: matches.map(\.id), initial: true) {
            if let id = selection?.wrappedValue, !matches.contains(where: { $0.id == id }) {
                selection?.wrappedValue = nil
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                RecordEditor(category: category ?? .other) {
                    category = nil
                    query = ""
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { adding = false }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Search titles, text and tags")
        .sheet(isPresented: $exporting) {
            ReportBuilder(records: matches)
        }
        .navigationTitle("Medical Records")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Export PDF", systemImage: "square.and.arrow.up") { exporting = true }
                    .disabled(matches.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: {
                    Label("Add record", systemImage: "plus")
                }
                .accessibilityHint("Create a record with an optional image or PDF.")
            }
        }
    }
}

struct RecordLink: View {
    let record: MedicalRecord

    var body: some View {
        NavigationLink {
            RecordDetails(id: record.id)
        } label: {
            RecordRow(record: record)
        }
    }
}

struct RecordRow: View {
    let record: MedicalRecord

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: record.category)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: record.title).font(.headline)
                Text(record.date, style: .date).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
