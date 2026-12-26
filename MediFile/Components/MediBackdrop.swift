import SwiftUI

/// Static, size-adaptive artwork behind the native scrolling surfaces.
private struct MediBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    let accent: Color

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            if contrast == .standard {
                LinearGradient(
                    colors: dark
                        ? [Color(red: 0.035, green: 0.13, blue: 0.16), Color(red: 0.035, green: 0.055, blue: 0.10)]
                        : [Color(red: 0.89, green: 0.98, blue: 0.97), Color(red: 0.96, green: 0.97, blue: 1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                EllipticalGradient(colors: [accent.opacity(0.21), .clear],
                                   center: .topTrailing, endRadiusFraction: 0.78)
                EllipticalGradient(colors: [.cyan.opacity(0.16), .clear],
                                   center: .bottomLeading, endRadiusFraction: 0.65)
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    for index in 0..<5 {
                        let offset = CGFloat(index) * 12
                        var wave = Path()
                        wave.move(to: CGPoint(x: 0, y: h * 0.32 + offset))
                        wave.addCurve(to: CGPoint(x: w, y: h * 0.12 + offset),
                                      control1: CGPoint(x: w * 0.42, y: h * 0.35 + offset),
                                      control2: CGPoint(x: w * 0.58, y: h * 0.03 + offset))
                        context.stroke(wave, with: .color(accent.opacity(0.10)), lineWidth: 1)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func mediBackdrop(_ accent: Color = .teal) -> some View {
        scrollContentBackground(.hidden)
            .background { MediBackdrop(accent: accent) }
    }
}
