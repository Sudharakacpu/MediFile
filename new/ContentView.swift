import SwiftUI

/// Temporary read-only integration screen for verifying the selected data source.
struct ContentView: View {
    let service: any HealthKitServiceProtocol
    @State private var medications: [HealthMedication] = []
    @State private var events: [HealthDoseEvent] = []
    @State private var state = LoadState.idle

    private enum LoadState { case idle, loading, loaded, failed }

    var body: some View {
        NavigationStack {
            List {
                if service.isDemo {
                    Label("Simulator demo · Sample data", systemImage: "testtube.2")
                } else {
                    Text("Read medications and the last seven days of dose history from Apple Health. This information stays on this device.")
                }
                if !service.isAvailable() {
                    Text("Health data is unavailable on this device.")
                } else {
                    Button {
                        Task { await load() }
                    } label: {
                        if service.isDemo {
                            Text("Reload sample data")
                        } else {
                            Text("Read from Apple Health")
                        }
                    }
                    .disabled(state == .loading)
                    .accessibilityHint("Updates the medication list and recent dose history.")
                }
                switch state {
                case .idle:
                    EmptyView()
                case .loading:
                    ProgressView("Reading medications…")
                case .failed:
                    Text("Unable to read medications. Please try again.")
                case .loaded:
                    if medications.isEmpty && events.isEmpty {
                        Text("No records are visible. There may be no entries or access may be limited.")
                    } else {
                        Section("Medications") {
                            ForEach(medications, id: \.conceptData) { medication in
                                Text(verbatim: medication.name)
                            }
                        }
                        Section("Dose events in the last seven days") {
                            ForEach(events) { event in
                                DoseEventRow(event: event)
                            }
                        }
                    }
                }
            }
            .navigationTitle("MedPulse")
            .task {
                if service.isDemo && service.isAvailable() { await load() }
            }
        }
    }

    private func load() async {
        guard state != .loading else { return }
        state = .loading
        medications = []
        events = []
        do {
            try await service.requestAuthorization()
            let end = Date.now
            let start = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? end
            medications = try await service.fetchMedications()
            events = try await service.fetchDoseEvents(in: DateInterval(start: start, end: end))
            try Task.checkCancellation()
            state = .loaded
        } catch {
            state = Task.isCancelled ? .idle : .failed
        }
    }
}

private struct DoseEventRow: View {
    let event: HealthDoseEvent

    var body: some View {
        VStack(alignment: .leading) {
            switch event.status {
            case .taken: Label("Taken", systemImage: "checkmark.circle")
            case .skipped: Label("Skipped", systemImage: "forward.end")
            case .snoozed: Label("Snoozed", systemImage: "clock")
            case .notLogged: Label("Not logged", systemImage: "minus.circle")
            case .notInteracted: Label("No response", systemImage: "bell")
            case .notificationNotSent: Label("Notification not sent", systemImage: "bell.slash")
            case .unknown: Label("Unknown", systemImage: "questionmark.circle")
            }
            Text(event.sampleDate, format: .dateTime.month().day().hour().minute())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ContentView(service: MockHealthKitService())
}
