import SwiftUI

struct DashboardView: View {
    @Environment(AccessModel.self) private var access
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let member: FamilyMember
    let history: MedicalHistory
    @Binding var tab: AppTab
    @Binding var category: RecordCategory?
    @State private var filter: RecordCategory?

    private var recent: [MedicalRecord] {
        history.records.filter { filter == nil || $0.category == filter }.sorted { $0.date > $1.date }
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                let wide = geometry.size.width >= 710 && !typeSize.isAccessibilitySize
                let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(spacing: 24))
                layout {
                    overview
                    library
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("MediFile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { tab = .profile } label: {
                    Image(systemName: "person.crop.circle.fill").font(.title2)
                }
                .accessibilityLabel("Open profile")
            }
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 18) {
            Menu {
                ForEach(access.family) { profile in
                    Button(profile.name) { access.select(profile) }
                }
                Button("Manage profiles", systemImage: "person.2") { tab = .profile }
            } label: {
                FileBanner {
                    Label(member.scope.accountID == "demo" ? "Demo profile" : "Active profile", systemImage: "person.fill")
                        .font(.caption.bold())
                    HStack {
                        if let photo = member.photo {
                            ProfilePortrait(data: photo, diameter: 40)
                        }
                        Text(verbatim: member.name).font(.title.bold())
                        Image(systemName: "chevron.down").font(.caption)
                    }
                    Text("^[\(history.records.count) record](inflect: true) in your library").font(.subheadline)
                }
            }
            .accessibilityHint("Switch or manage family profiles.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 92), spacing: 10)], spacing: 10) {
                Button { tab = .scan } label: { tile("Scan", "doc.viewfinder", .teal) }
                NavigationLink { RecordEditor() } label: { tile("Add record", "doc.badge.plus", .indigo) }
                NavigationLink { VisitEditor() } label: { tile("Add visit", "calendar.badge.plus", .orange) }
            }
            .buttonStyle(.plain)
            HStack {
                Text("Next appointment").font(.headline)
                Spacer()
                Button("View all") { tab = .appointments }.font(.subheadline)
                    .accessibilityLabel("View all appointments")
            }
            if let next = history.appointments.filter({ $0.date >= .now }).min(by: { $0.date < $1.date }) {
                NavigationLink {
                    VisitDetails(visit: next)
                } label: {
                    HStack(spacing: 14) {
                        VStack {
                            Text(next.date, format: .dateTime.month(.abbreviated)).font(.caption.bold())
                            Text(next.date, format: .dateTime.day()).font(.title.bold())
                        }
                        .padding(12)
                        .foregroundStyle(MediStyle.accent)
                        .background(MediStyle.accent.opacity(0.11), in: .rect(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: next.doctor).font(.headline)
                            if !next.hospital.isEmpty { Text(verbatim: next.hospital).foregroundStyle(.secondary) }
                            Text(next.date, style: .time).font(.subheadline.bold()).foregroundStyle(MediStyle.accent)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }.mediCard()
                }.buttonStyle(.plain)
            } else {
                NavigationLink { VisitEditor() } label: {
                    Label("Schedule an appointment", systemImage: "calendar.badge.plus").mediCard()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ title: LocalizedStringKey, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 9) {
            Image(systemName: symbol).font(.title2)
                .frame(width: 44, height: 44)
                .background(color.opacity(0.17), in: .circle)
            Text(title).font(.caption.bold()).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 98)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Recent records").font(.headline)
                Spacer()
                Button("View all") {
                    category = filter
                    tab = .records
                }.font(.subheadline).accessibilityLabel("View all matching records")
            }
            CategoryStrip(selection: $filter)
            let visible = recent.prefix(4)
            VStack(spacing: 12) {
                if visible.isEmpty {
                    NavigationLink { RecordEditor(category: filter ?? .other) } label: {
                        Label("Add your first record here", systemImage: "plus.circle")
                            .frame(minHeight: 54)
                    }
                }
                ForEach(visible) { record in
                    NavigationLink { RecordDetails(id: record.id) } label: {
                        HStack {
                            RecordRow(record: record)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    if record.id != visible.last?.id { Divider() }
                }
            }
            .buttonStyle(.plain)
            .mediCard()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: filter)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    ContentView(model: .demo()).environment(AccessModel())
}
