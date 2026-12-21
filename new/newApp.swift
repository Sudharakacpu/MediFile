import SwiftUI

/// Selects an isolated demo source for Simulator runs.
@main
struct MedPulseApp: App {
    #if targetEnvironment(simulator)
    private let service = MockHealthKitService()
    #else
    private let service = HealthKitService()
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView(service: service)
        }
    }
}
