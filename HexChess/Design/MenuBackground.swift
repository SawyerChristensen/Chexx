import HexChessUI
import SwiftUI

/// What the home screen sits on: white, or the system's dark grey in dark mode, whatever the theme.
struct MenuBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    /// The same colour, for what is filled with it: the tab bar and the outlined buttons.
    static func color(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .platformSystemGray6 : .white
    }

    /// The pale accent under the menu's pickers and text fields.
    static func track(_ colorScheme: ColorScheme, _ theme: AppTheme) -> Color {
        theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.13)
    }

    var body: some View {
        Self.color(colorScheme)
    }
}
