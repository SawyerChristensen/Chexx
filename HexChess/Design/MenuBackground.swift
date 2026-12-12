import HexChessUI
import SwiftUI

/// What the home screen sits on: white, or in dark mode the system's own background, whatever the
/// theme: black on a phone's or an iPad's screen, its raised dark grey where iOS raises a page, and
/// the window's dark grey on a Mac.
struct MenuBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    /// The same colour, for what is filled with it (the outlined buttons) and for the words on what
    /// is filled with the accent.
    static func color(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .platformSystemBackground : .white
    }

    /// What stands raised off the page, the game-over card: white, or in dark mode the dark grey
    /// iOS raises a sheet in (#1C1C1E), off the page's black (Sawyer, December 2026). On a Mac it
    /// is the page's own colour, as it was.
    static func raised(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .platformSystemGray6 : .white
    }

    /// What a menu button stands on, so that an outlined one is filled with it and a filled one's
    /// words are cut out of it: the page, or the raised card (`menuIsRaised`).
    static func color(_ colorScheme: ColorScheme, raised: Bool) -> Color {
        raised ? Self.raised(colorScheme) : color(colorScheme)
    }

    /// The pale accent under the menu's pickers and text fields.
    static func track(_ colorScheme: ColorScheme, _ theme: AppTheme) -> Color {
        theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.13)
    }

    var body: some View {
        Self.color(colorScheme)
    }
}

extension EnvironmentValues {
    /// The menu buttons in here stand on the raised card (`MenuBackground.raised`), not the page.
    @Entry var menuIsRaised = false
}
