import SwiftUI

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255
        )
    }
}

/// The same sky the web app draws behind Fella.
struct SkyGradient: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(hex: 0x123c66), Color(hex: 0x1c4f80), Color(hex: 0x2d6698)]
                : [Color(hex: 0x246aa8), Color(hex: 0x2f78b6), Color(hex: 0x7db7e0)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct FellaMark: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    colors: [.white, Color(hex: 0xf3ecd9)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
            HStack(spacing: 13) {
                ForEach(0..<2, id: \.self) { _ in
                    Capsule().fill(Color(hex: 0x16161a)).frame(width: 9, height: 18)
                }
            }
        }
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
    }
}

extension View {
    func fellaPill() -> some View {
        font(.headline)
            .foregroundStyle(Color(hex: 0x16161a))
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
            .background(Color(hex: 0xf7f4ee), in: Capsule())
    }
}
