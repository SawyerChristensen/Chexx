import HexChessUI
import SwiftUI

/// The king and the title: full size, but smaller over the single-player page.
struct MenuHeader: View {
    let isFull: Bool

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: (isFull ? 10 : 4) * scale) {
            // The white king, filled white and outlined in black. In dark mode the asset's dark
            // variant adds a white outline round that, so the king stands out from the page
            // (Sawyer, December 2026); wherever the king logo is shown it comes from this asset.
            Image("white_king_logo")
                .resizable()
                .scaledToFit()
                .frame(height: (isFull ? 136 : 72) * scale)
            PulsingTitleText(
                fontSize: (isFull ? 40 : 30) * scale,
                color: colorScheme == .dark ? .white : .black)
        }
    }
}

// Isolated in its own view so the repeatForever scale animation's implicit
// transaction only ever re-renders this Text, not all of PlayTab's body.
private struct PulsingTitleText: View {
    let fontSize: CGFloat
    let color: Color

    @State private var scale: CGFloat = 0.98

    var body: some View {
        Text("Hex Chess")
            .font(.system(size: fontSize, weight: .semibold, design: .serif))
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .scaleEffect(scale)
            .accessibilityIdentifier(A11y.Menu.title)
            .onAppear {
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    scale = 1.02
                }
            }
    }
}
