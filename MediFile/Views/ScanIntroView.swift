import SwiftUI

struct ScanIntroView: View {
    @Environment(DashboardModel.self) private var model

    var body: some View {
        List {
            FileBanner(scanning: true) {
                Text("Capture a record").font(.title2.bold())
                Label("On-device text recognition", systemImage: "lock.fill").font(.subheadline)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            Section {
                if model.member.scope.accountID == "demo" {
                    Label("Use fictional documents only in the demo.", systemImage: "info.circle")
                }
                if DocumentCamera.supported {
                    NavigationLink {
                        RecordEditor(start: .camera)
                    } label: {
                        Label("Scan a document", systemImage: "doc.viewfinder")
                            .font(.headline).frame(minHeight: 48)
                    }
                } else {
                    Text("Document camera unavailable. Import a file or try the sample below.")
                }
                NavigationLink {
                    RecordEditor()
                } label: {
                    HStack(spacing: 12) {
                        FeatureIcon(symbol: "square.and.arrow.down")
                        VStack(alignment: .leading) {
                            Text("Import a document").font(.headline)
                            Text("Photos, images or PDFs").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 6)
                }
                NavigationLink {
                    RecordEditor(start: .sample)
                } label: {
                    HStack(spacing: 12) {
                        FeatureIcon(symbol: "text.viewfinder")
                        VStack(alignment: .leading) {
                            Text("Try a sample scan").font(.headline)
                            Text("Review two pages of sample text").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 6)
                }
            } footer: {
                Text("Text recognition runs on this device. For imported files, choose Recognize Text in the editor. Review the results before saving.")
            }
            Section("Scanning tips") {
                Label("Lay the page flat.", systemImage: "doc")
                Label("Use even lighting without glare.", systemImage: "sun.max")
                Label("Keep all four corners in view.", systemImage: "viewfinder")
            }
        }
        .mediBackdrop(.mint)
        .navigationTitle("Scan")
    }
}

#Preview {
    NavigationStack { ScanIntroView() }.environment(DashboardModel.demo())
}
