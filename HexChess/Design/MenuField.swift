import HexChessUI
import SwiftUI

extension View {
    /// A text field in the menu's look: the menu's serif on the pale hexagon-ended track that the
    /// pickers sit on, a little taller than a picker, times `menuScale`.
    func menuField() -> some View {
        modifier(MenuField())
    }
}

private struct MenuField: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.menuScale) private var scale

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 19 * scale, design: .serif))
            // Clear of the pointed ends, as on the buttons.
            .padding(.horizontal, Self.height * scale / 3)
            .frame(height: Self.height * scale)
            .background { HexagonEdgeRectangleShape().fill(MenuBackground.track(colorScheme, theme)) }
    }

    private static let height: CGFloat = 54
}
