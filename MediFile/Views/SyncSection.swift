import SwiftUI

struct SyncSection: View {
    let sync: SyncModel
    @Environment(DashboardModel.self) private var dashboard
    @State private var confirming = false

    var body: some View {
        Section {
            if sync.running {
                ProgressView("Syncing medical records…")
            } else {
                if let pending = sync.pending {
                    LabeledContent("Pending changes", value: pending.formatted())
                }
                if let message = sync.message { Text(message) }
                Button("Sync now", systemImage: "arrow.triangle.2.circlepath.icloud") {
                    confirming = true
                }
                .accessibilityHint("Review which information will be transferred.")
            }
        } header: {
            Text("Cloud sync")
        } footer: {
            Text("Sync runs on request. Offline changes are kept until your next sync. Appointments stay on this device.")
        }
        .task { await sync.updateCount() }
        .confirmationDialog("Sync this profile with Firebase?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Sync records and attachments") { sync.start(dashboard: dashboard) }
        } message: {
            Text("Send and receive record titles, dates, categories, tags, notes, verified text and original attachments. Deletions also apply across devices.")
        }
    }
}
