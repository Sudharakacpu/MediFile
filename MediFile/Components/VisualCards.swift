import SwiftUI

/// Decorative paper stack shared by the account, dashboard and scanning screens.
struct FileArtwork: View {
    var scanning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.1)).frame(width: 112, height: 112)
            RoundedRectangle(cornerRadius: 9)
                .fill(.mint.opacity(0.75)).frame(width: 64, height: 82)
                .rotationEffect(.degrees(revealed ? -15 : -4)).offset(x: -9)
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "cross.fill").font(.title3).foregroundStyle(MediStyle.deep)
                ForEach([40, 32, 38], id: \.self) { width in
                    Capsule().fill(MediStyle.deep.opacity(0.24)).frame(width: CGFloat(width), height: 4)
                }
            }
            .frame(width: 64, height: 82)
            .background(.white, in: .rect(cornerRadius: 9))
            .rotationEffect(.degrees(scanning ? 0 : 9))
            .offset(x: 5, y: -3)
            if scanning {
                Capsule().fill(.mint).frame(width: 104, height: 4)
                    .shadow(color: .mint, radius: 4)
                    .offset(y: reduceMotion ? 0 : revealed ? 30 : -32)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle).symbolRenderingMode(.palette)
                    .foregroundStyle(MediStyle.deep, Color.mint)
                    .offset(x: 32, y: 31)
            }
        }
        .frame(width: 116, height: 116)
        .accessibilityHidden(true)
        .onAppear {
            let motion = scanning ? Animation.easeInOut(duration: 1.8).repeatForever(autoreverses: true) : .spring(duration: 0.6)
            withAnimation(reduceMotion ? nil : motion) { revealed = true }
        }
    }
}

struct FileBanner<Content: View>: View {
    var scanning = false
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
            if !size.isAccessibilitySize { FileArtwork(scanning: scanning) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background {
            LinearGradient(colors: [Color(red: 0.015, green: 0.19, blue: 0.23), MediStyle.deep,
                                    Color(red: 0.01, green: 0.42, blue: 0.4)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(alignment: .bottomTrailing) {
                    Circle().stroke(.white.opacity(0.09), lineWidth: 28)
                        .frame(width: 170, height: 170).offset(x: 34, y: 78)
                }
        }
        .clipShape(.rect(cornerRadius: 26))
    }
}

extension RecordCategory {
    var tint: Color {
        switch self {
        case .laboratory: .blue
        case .prescription: .purple
        case .consultation: MediStyle.accent
        case .certificate: .indigo
        case .other: .secondary
        }
    }
}

struct CategoryIcon: View {
    let category: RecordCategory

    var body: some View {
        Image(systemName: category.symbol)
            .font(.title3.weight(.medium))
            .foregroundStyle(category.tint)
            .frame(width: 44, height: 44)
            .background(category.tint.opacity(0.12), in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

extension View {
    func mediCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }
}
