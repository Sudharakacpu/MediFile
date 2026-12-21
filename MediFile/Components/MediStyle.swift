import SwiftUI

/// Adaptive semantic colors shared by navigation, symbols and primary actions.
enum MediStyle {
    static let deep = Color(red: 0.01, green: 0.31, blue: 0.31)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.35, green: 0.91, blue: 0.83, alpha: 1)
            : UIColor(red: 0.01, green: 0.37, blue: 0.36, alpha: 1)
    })
}

struct FeatureIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(MediStyle.accent)
            .frame(width: 44, height: 44)
            .background(MediStyle.accent.opacity(0.12), in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct PrimaryAction: View {
    let title: LocalizedStringKey
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(MediStyle.deep)
        .foregroundStyle(.white)
    }
}

extension RecordCategory {
    var title: LocalizedStringResource {
        switch self {
        case .laboratory: "Laboratory reports"
        case .prescription: "Prescriptions"
        case .consultation: "Consultations"
        case .certificate: "Medical certificates"
        case .other: "Other documents"
        }
    }

    var symbol: String {
        switch self {
        case .laboratory: "testtube.2"
        case .prescription: "pills"
        case .consultation: "stethoscope"
        case .certificate: "checkmark.seal"
        case .other: "doc.text"
        }
    }
}
