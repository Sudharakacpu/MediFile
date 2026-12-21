import SwiftUI
import UIKit
import FirebaseCore

/// Connect Firebase to the SwiftUI lifecycle without creating a second entry point.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if FirebaseApp.app() == nil,
           Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil {
            FirebaseApp.configure()
        }
        return true
    }
}

@main
struct MediFileApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var access = AccessModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            AccessGate(access: access)
                .onOpenURL { url in
                    if let route = WidgetRoute(url) { access.route = route }
                }
        }
        .onChange(of: phase) {
            if phase == .background { access.lock() }
        }
    }
}

/// Keeps private views out of the app switcher and tears down navigation on lock.
struct AccessGate: View {
    let access: AccessModel
    @Environment(\.scenePhase) private var phase
    @AppStorage("mediFile.introComplete") private var introComplete = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Group {
                if !introComplete {
                    WelcomeView { introComplete = true }
                } else if access.phase == .open, let dashboard = access.dashboard {
                    ContentView(model: dashboard)
                        .id(ObjectIdentifier(dashboard))
                        .environment(access)
                } else if access.phase == .signedOut {
                    AccountView(access: access)
                } else if access.phase == .locked {
                    UnlockView(access: access)
                } else {
                    ProgressView("Opening MediFile…")
                }
            }
            .opacity(phase == .active ? 1 : 0)
            .accessibilityHidden(phase != .active)
            if phase != .active {
                MediStyle.deep.ignoresSafeArea()
                Label("MediFile", systemImage: "lock.fill").font(.title.bold()).foregroundStyle(.white)
            }
        }
        .tint(MediStyle.accent)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: introComplete)
        .task { access.restore() }
    }
}
