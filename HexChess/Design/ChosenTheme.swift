import HexChessUI
import SwiftUI

extension View {
    /// Draws this view and everything it shows in the theme chosen in Settings, and redraws it the
    /// moment another is chosen. On the window's root and the Mac's Settings window.
    func themed() -> some View {
        modifier(ChosenTheme())
    }
}

extension AppTheme {
    /// The theme chosen in Settings, for what is not a view and reads it once: the Live Activity,
    /// at the start of a game. Beige if none is chosen, or one this version does not know.
    static func chosen(in defaults: UserDefaults) -> AppTheme {
        defaults.string(for: .theme).flatMap(AppTheme.init(rawValue:)) ?? .beige
    }
}

/// The stored choice (`SettingsKey.theme`), into the environment, where every view that draws the
/// board or the accent reads it (`appTheme`); and as the tint, for the system's own controls (a
/// switch, the selected tab). An id this version does not know reads as beige.
///
/// `Color.accentColor` is the asset catalogue's beige whatever the tint: use the theme's `accent`.
private struct ChosenTheme: ViewModifier {
    @AppStorage(SettingsKey.theme.name) private var theme = AppTheme.beige

    func body(content: Content) -> some View {
        content
            .environment(\.appTheme, theme)
            .tint(theme.accent)
    }
}
