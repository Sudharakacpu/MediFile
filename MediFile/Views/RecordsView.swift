import SwiftUI
import Charts

struct RecordsView: View {
    let records: [MedicalRecord]
    @Binding var category: RecordCategory?
    var selection: Binding<UUID?>? = nil
    private enum TagFilter: Hashable {
        case all, untagged, named(String)
    }

    @State private var tagFilter = TagFilter.all
    @State private var pinnedOnly = false
    @State private var query = ""
    @State private var adding = false
    @State private var exporting = false

    @Environment(\.calendar) private var calendar
    @State private var period = Period.all
    @State private var start = Date.now
    @State private var end = Date.now

    private enum Period { case all, today, month, previousMonth, custom }

    /// Half-open intervals include the entire last day, even across daylight saving changes.
    private var dateRange: Range<Date>? {
        let now = Date.now
        switch period {
        case .all: return nil
        case .today:
            return calendar.dateInterval(of: .day, for: now).map { $0.start..<$0.end }
        case .month:
            return calendar.dateInterval(of: .month, for: now).map { $0.start..<$0.end }
        case .previousMonth:
            guard let previous = calendar.date(byAdding: .month, value: -1, to: now) else { return nil }
            return calendar.dateInterval(of: .month, for: previous).map { $0.start..<$0.end }
        case .custom:
            guard let last = calendar.dateInterval(of: .day, for: end) else { return nil }
            return calendar.startOfDay(for: min(start, end))..<last.end
        }
    }

    private var candidates: [MedicalRecord] {
        let range = dateRange
        return records.filter { record in
            guard range?.contains(record.date) != false else { return false }
            return (!pinnedOnly || record.isPinned) && matchesSearch(record)
        }
    }

    /// Match whole tags so selecting “lab” does not include “laboratory”.
    private var overviewRecords: [MedicalRecord] {
        guard tagFilter != .all else { return candidates }
        return candidates.filter { record in
            let tags = DocumentClassifier.normalizedTags(record.tags)
            switch tagFilter {
            case .all: return true
            case .untagged: return tags.isEmpty
            case .named(let key): return tags.contains { $0.lowercased() == key }
            }
        }
    }

    private var tagPicker: some View {
        let visible = candidates.filter { category == nil || category == $0.category }
        let groups = visible.map { DocumentClassifier.normalizedTags($0.tags) }
        let index = Dictionary(grouping: groups.joined(), by: { $0.lowercased() })
        let keys = index.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let untagged = groups.count(where: { $0.isEmpty })
        return Picker(selection: $tagFilter) {
            Text("All tags").tag(TagFilter.all)
            Text("Untagged (\(untagged))").tag(TagFilter.untagged)
            ForEach(keys, id: \.self) { key in
                let entries = index[key] ?? []
                Text("\(entries.first ?? key) (\(entries.count))").tag(TagFilter.named(key))
            }
            if case .named(let key) = tagFilter, index[key] == nil {
                Text("\(key) (0)").tag(TagFilter.named(key))
            }
        } label: {
            Label("Browse tags", systemImage: "tag")
        }
        .pickerStyle(.menu)
        .accessibilityHint("Filters records by one exact tag or finds records without tags.")
    }

    private var matches: [MedicalRecord] {
        overviewRecords.filter { category == nil || $0.category == category }.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.date > $1.date
        }
    }

    private func matchesSearch(_ item: MedicalRecord) -> Bool {
        return (query.isEmpty || item.title.localizedStandardContains(query)
                || item.verifiedText.localizedStandardContains(query) || item.tags.localizedStandardContains(query))
    }

    var body: some View {
        List {
            CategoryStrip(selection: $category)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            Section {
                tagPicker
                Toggle(isOn: $pinnedOnly) {
                    Label("Pinned only", systemImage: "pin.fill")
                }
                Picker(selection: $period) {
                    Text("All dates").tag(Period.all)
                    Text("Today").tag(Period.today)
                    Text("This month").tag(Period.month)
                    Text("Last month").tag(Period.previousMonth)
                    Text("Custom range").tag(Period.custom)
                } label: {
                    Label("Record date", systemImage: "calendar")
                }
                .pickerStyle(.menu)
                if period == .custom {
                    DatePicker("From", selection: $start, displayedComponents: .date)
                        .onChange(of: start) {
                            if start > end { end = start }
                        }
                    DatePicker("Through", selection: $end, in: calendar.startOfDay(for: start)...,
                               displayedComponents: .date)
                }
            }
            Section {
                DisclosureGroup {
                    RecordBreakdown(records: overviewRecords, selection: $category)
                } label: {
                    Label("Records overview", systemImage: "chart.pie")
                }
            }
            Section("Medical timeline") {
                if matches.isEmpty {
                    ContentUnavailableView {
                        Label("No matching records", systemImage: "folder")
                    } actions: {
                        Button("Clear filters") {
                            tagFilter = .all
                            pinnedOnly = false
                            period = .all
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
                    tagFilter = .all
                    pinnedOnly = false
                    period = .all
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
        .mediBackdrop(.blue)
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
                if record.isPinned {
                    Label("Pinned", systemImage: "pin.fill")
                        .font(.caption.bold()).foregroundStyle(MediStyle.accent)
                }
                Text(verbatim: record.title).font(.headline)
                Text(record.date, style: .date).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Compare categories within the search, date and pin filters before narrowing the timeline.
private struct RecordBreakdown: View {
    let records: [MedicalRecord]
    @Binding var selection: RecordCategory?

    var body: some View {
        let totals = Dictionary(grouping: records, by: \.category).mapValues(\.count)
        let categories = RecordCategory.allCases.filter { totals[$0] != nil }
        if records.isEmpty {
            Text("No records to summarize with these filters.")
                .foregroundStyle(.secondary)
        } else {
            Chart(categories, id: \.self) { category in
                SectorMark(
                    angle: .value("Records", totals[category, default: 0]),
                    innerRadius: .ratio(0.64),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(category.tint)
                .opacity(selection == nil || selection == category ? 1 : 0.35)
            }
            .frame(height: 170)
            .overlay {
                Text(records.count, format: .number)
                    .font(.title.bold())
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: 88)
            }
            .accessibilityHidden(true)
            Button {
                selection = nil
            } label: {
                HStack {
                    Text("All categories")
                    Spacer()
                    Text(records.count, format: .number)
                    if selection == nil { Image(systemName: "checkmark") }
                }
                .frame(minHeight: 44)
            }
            .accessibilityAddTraits(selection == nil ? .isSelected : [])
            ForEach(categories, id: \.self) { category in
                Button {
                    selection = selection == category ? nil : category
                } label: {
                    HStack {
                        CategoryIcon(category: category)
                        Text(category.title).foregroundStyle(.primary)
                        Spacer()
                        Text(totals[category, default: 0], format: .number).monospacedDigit()
                        if selection == category { Image(systemName: "checkmark") }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selection == category ? .isSelected : [])
                .accessibilityHint("Toggles this category in the medical timeline.")
            }
        }
    }
}
