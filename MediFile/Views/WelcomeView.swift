import SwiftUI

struct WelcomeView: View {
    let finish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                FileBanner {
                    Text("MediFile").font(.largeTitle.bold())
                    Text("Your family’s medical history, in one place.").font(.headline)
                }
                feature("folder", "Find a record", "Browse reports, prescriptions and consultation notes by category.")
                feature("calendar", "Plan your next visit", "See upcoming appointments and review past visits.")
                feature("person.crop.circle", "Explore safely", "This demo uses fictional records. Please keep personal medical information out of the demo.")
                PrimaryAction(title: "Continue", symbol: "arrow.right", action: finish)
                    .accessibilityHint("Continue to MediFile.")
            }
            .padding(24)
            .frame(maxWidth: 530)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            FeatureIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    WelcomeView {}
}
