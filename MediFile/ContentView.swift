import SwiftUI

enum AppTab: Hashable {
    case home, records, scan, appointments, profile
}

/// Owns the selected tab and shares a single profile snapshot across destinations.
struct ContentView: View {
    let model: DashboardModel
    @Environment(AccessModel.self) private var access
    @State private var tab = AppTab.home
    @State private var category: RecordCategory?

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedRecord: UUID?
    @State private var followUps = false
    @State private var routeToken = UUID()
    @State private var readyForLinks = false

    private func appointmentStack(_ history: MedicalHistory) -> some View {
        NavigationStack {
            AppointmentsView(visits: history.appointments, followUpsOnly: followUps)
        }
        .id(routeToken)
    }

    private func compactLayout(_ history: MedicalHistory) -> some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack {
                    DashboardView(member: model.member, history: history, tab: $tab, category: $category)
                }
            }
            Tab("Medical Records", systemImage: "folder", value: AppTab.records) {
                NavigationStack {
                    RecordsView(records: history.records, category: $category)
                }
            }
            Tab("Scan", systemImage: "doc.viewfinder", value: AppTab.scan) {
                NavigationStack { ScanIntroView() }
            }
            Tab("Appointments", systemImage: "calendar", value: AppTab.appointments) {
                appointmentStack(history)
            }
            Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                NavigationStack { ProfileView(member: model.member) }
            }
        }
    }

    private var sidebar: some View {
        List(selection: Binding<AppTab?>(get: { tab }, set: { if let selected = $0 { tab = selected } })) {
            Label("Home", systemImage: "house").tag(AppTab.home)
            Label("Medical Records", systemImage: "folder").tag(AppTab.records)
            Label("Scan", systemImage: "doc.viewfinder").tag(AppTab.scan)
            Label("Appointments", systemImage: "calendar").tag(AppTab.appointments)
            Label("Profile", systemImage: "person.crop.circle").tag(AppTab.profile)
        }
        .navigationTitle("MediFile")
    }

    @ViewBuilder
    private func wideLayout(_ history: MedicalHistory) -> some View {
        if tab == .records {
            NavigationSplitView {
                sidebar
            } content: {
                RecordsView(records: history.records, category: $category, selection: $selectedRecord)
                    .navigationSplitViewColumnWidth(min: 260, ideal: 340)
            } detail: {
                NavigationStack {
                    if let selectedRecord, history.records.contains(where: { $0.id == selectedRecord }) {
                        RecordDetails(id: selectedRecord)
                    } else {
                        ContentUnavailableView("Select a record", systemImage: "folder")
                    }
                }
                .id(selectedRecord)
            }
        } else {
            NavigationSplitView {
                sidebar
            } detail: {
                switch tab {
                case .home, .records:
                    NavigationStack {
                        DashboardView(member: model.member, history: history, tab: $tab, category: $category)
                    }
                case .scan: NavigationStack { ScanIntroView() }
                case .appointments: appointmentStack(history)
                case .profile: NavigationStack { ProfileView(member: model.member) }
                }
            }
        }
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView("Loading history…")
            case .failed:
                ContentUnavailableView {
                    Label("History unavailable", systemImage: "folder.badge.questionmark")
                } actions: {
                    Button("Try again") { Task { await model.load() } }
                }
            case .ready(let history):
                TabView(selection: $tab) {
                    Tab("Home", systemImage: "house", value: AppTab.home) {
                        NavigationStack {
                            DashboardView(member: model.member, history: history, tab: $tab, category: $category)
                        }
                    }
                    Tab("Medical Records", systemImage: "folder", value: AppTab.records) {
                        NavigationStack {
                            RecordsView(records: history.records, category: $category)
                        }
                    }
                    Tab("Scan", systemImage: "doc.viewfinder", value: AppTab.scan) {
                        NavigationStack { ScanIntroView() }
                    }
                    Tab("Appointments", systemImage: "calendar", value: AppTab.appointments) {
                        NavigationStack { AppointmentsView(visits: history.appointments) }
                    }
                    Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                        NavigationStack { ProfileView(member: model.member) }
                    }
                }
                .disabled(access.sync?.running == true)
                .overlay {
                    if let sync = access.sync, sync.running {
                        VStack(spacing: 16) {
                            ProgressView("Syncing medical records…")
                            Button("Cancel sync") { sync.cancel() }
                            Button("Lock MediFile") { access.lock() }
                        }
                        .padding(24)
                        .background(.regularMaterial, in: .rect(cornerRadius: 20))
                    }
                }
                .sensoryFeedback(.selection, trigger: tab)
            }
        }
        .environment(model)
        .tint(MediStyle.accent)
        .task {
            await model.load()
            await access.loadFamily()
            readyForLinks = true
        }
        .alert("MediFile", isPresented: Binding(get: { access.familyError != nil }, set: { if !$0 { access.familyError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error = access.familyError { Text(error) }
        }
    }
}

#Preview {
    ContentView(model: .demo())
        .environment(AccessModel())
}