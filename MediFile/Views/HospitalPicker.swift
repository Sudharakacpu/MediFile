import SwiftUI
import MapKit
import CoreLocation

private extension HospitalPin {
    var coordinate: CLLocationCoordinate2D {
        .init(latitude: latitude, longitude: longitude)
    }

    var region: MKCoordinateRegion {
        .init(center: coordinate, latitudinalMeters: 1800, longitudinalMeters: 1800)
    }
}

struct HospitalLocation: View {
    let name: String
    let pin: HospitalPin

    var body: some View {
        VStack(alignment: .leading) {
            Map(initialPosition: .region(pin.region), interactionModes: []) {
                Marker(name, coordinate: pin.coordinate)
            }
            .id(pin.coordinate.latitude.description + "/" + pin.coordinate.longitude.description)
            .frame(height: 145)
            .clipShape(.rect(cornerRadius: 14))
            if let address = pin.address { Text(verbatim: address).font(.subheadline) }
            Button("Open in Apple Maps", systemImage: "arrow.triangle.turn.up.right.diamond") {
                let item = MKMapItem(location: CLLocation(latitude: pin.latitude, longitude: pin.longitude), address: nil)
                item.name = name
                item.openInMaps(launchOptions: nil)
            }
            .buttonStyle(.borderless)
        }
    }
}

/// Requests one fix only after a tap. The device position is never assigned to the visit.
@MainActor @Observable
private final class MapLocator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var position: MapCameraPosition = .automatic
    var fix: CLLocation?
    var locating = false
    var showUser = false
    var unavailable = false

    func locate() {
        fix = nil
        unavailable = false
        locating = true
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        updateAuthorization()
    }

    private func updateAuthorization() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if locating { manager.requestLocation() }
        default:
            showUser = false
            unavailable = locating
            locating = false
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.updateAuthorization() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let point = locations.last?.coordinate else { return }
        Task { @MainActor in
            guard self.locating else { return }
            self.locating = false
            self.fix = locations.last
            self.showUser = true
            self.position = .region(.init(center: point, latitudinalMeters: 4000, longitudinalMeters: 4000))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.locating = false
            self.unavailable = true
        }
    }
}

/// Estimates use a single location fix and remain in memory while the visit is open.
struct TravelEstimate: View {
    let pin: HospitalPin
    let appointment: Date
    @State private var locator = MapLocator()
    @State private var walking = false
    @State private var loading = false
    @State private var arrival: Date?
    @State private var minutes: Int?
    @State private var failed = false

    var body: some View {
        Section {
            Picker("Travel mode", selection: $walking) {
                Text("Driving").tag(false)
                Text("Walking").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(loading || locator.locating)
            .onChange(of: walking) {
                arrival = nil
                minutes = nil
                failed = false
            }
            Button("Estimate travel time", systemImage: "clock") {
                arrival = nil
                minutes = nil
                failed = false
                locator.locate()
            }
            .disabled(loading || locator.locating)
            if loading || locator.locating {
                ProgressView("Checking travel time…")
            } else if locator.unavailable {
                Text("Location unavailable. Check Location Services and MediFile permissions in Settings.")
            } else if failed {
                Text("No estimate available. Check your connection or try another travel mode.")
            } else if let minutes, let arrival {
                LabeledContent("Travel time") { Text("\(minutes) min") }
                LabeledContent("Estimated arrival") {
                    Text(arrival, format: .dateTime.month().day().hour().minute())
                }
                if appointment > .now && arrival > appointment {
                    Label("Estimated arrival is after your appointment.", systemImage: "exclamationmark.triangle")
                }
            }
        } header: {
            Text("Trip to hospital")
        } footer: {
            Text("Tap Estimate to send your current location and hospital pin to Apple Maps. Estimates assume you leave at the time of the request.")
        }
        .task(id: locator.fix?.timestamp) {
            guard let origin = locator.fix else { return }
            loading = true
            defer { loading = false }
            let request = MKDirections.Request()
            request.source = MKMapItem(location: origin, address: nil)
            request.destination = MKMapItem(location: CLLocation(latitude: pin.latitude, longitude: pin.longitude), address: nil)
            request.transportType = walking ? .walking : .automobile
            do {
                let response = try await MKDirections(request: request).calculateETA()
                try Task.checkCancellation()
                minutes = Int(ceil(response.expectedTravelTime / 60))
                arrival = response.expectedArrivalDate
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

struct HospitalPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var locator = MapLocator()
    @State private var query: String
    @State private var selected: HospitalPin?
    @State private var region: MKCoordinateRegion?
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var message: LocalizedStringResource?
    let save: (String, HospitalPin) -> Void

    init(name: String, pin: HospitalPin?, save: @escaping (String, HospitalPin) -> Void) {
        _query = State(initialValue: name)
        _selected = State(initialValue: pin)
        self.save = save
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Hospital or clinic name", text: Binding(
                        get: { query },
                        set: { value in
                            query = value
                            if selected?.address != nil { selected = nil }
                        }
                    ))
                        .submitLabel(.search)
                        .onSubmit { search() }
                        .onChange(of: query) { results = []; message = nil }
                    Button("Search Apple Maps", systemImage: "magnifyingglass") { search() }
                        .disabled(searching)
                    if searching { ProgressView() }
                    if let message { Text(message) }
                    ForEach(results.indices, id: \.self) { index in
                        let item = results[index]
                        Button {
                            let point = item.location.coordinate
                            query = item.name ?? query
                            choose(point, address: item.address?.fullAddress)
                            if let selected { locator.position = .region(selected.region) }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(verbatim: item.name ?? query).bold()
                                Text(verbatim: item.address?.fullAddress ?? "").foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Search by name or leave the field blank to find hospitals near the map center. Apple Maps receives your search and map area.")
                }
                Section {
                    Button("Show my location", systemImage: "location.fill") { locator.locate() }
                        .disabled(locator.locating)
                    if locator.locating { ProgressView("Finding your location…") }
                    MapReader { proxy in
                        Map(position: $locator.position) {
                            if locator.showUser { UserAnnotation() }
                            if let selected { Marker("Hospital", coordinate: selected.coordinate) }
                        }
                        .onMapCameraChange { region = $0.region }
                        .onTapGesture { location in
                            if let point = proxy.convert(location, from: .local) {
                                choose(point, address: nil)
                            }
                        }
                    }
                    .frame(height: 285)
                    .listRowInsets(EdgeInsets())
                    if let selected {
                        if let address = selected.address { Text(verbatim: address) }
                        else { Label("Pin selected", systemImage: "mappin") }
                    }
                } footer: {
                    Text("Tap the map to place the hospital pin. The blue dot shows your device location and is not saved.")
                }
            }
            .navigationTitle("Hospital location")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if let selected { locator.position = .region(selected.region) } }
            .alert("Location unavailable", isPresented: $locator.unavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check Location Services and MediFile permissions in Settings. You can still search or tap the map.")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use pin") {
                        guard let selected else { return }
                        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(name.isEmpty ? String(localized: "Pinned location") : name, selected)
                        dismiss()
                    }
                    .disabled(selected == nil || searching)
                }
            }
        }
    }

    private func choose(_ point: CLLocationCoordinate2D, address: String?) {
        selected = HospitalPin(latitude: point.latitude, longitude: point.longitude, address: address)
        results = []
        message = nil
    }

    private func search() {
        guard !searching else { return }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term.isEmpty ? String(localized: "Hospital") : term
        if let region { request.region = region }
        selected = nil
        searching = true
        message = nil
        results = []
        Task {
            defer { searching = false }
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard term == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                results = Array(response.mapItems.prefix(6))
                if results.isEmpty { message = "No places found. Try a different name." }
            } catch { message = "Search unavailable. Try another name or tap the map." }
        }
    }
}
