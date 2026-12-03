import SwiftUI

/// What the home screen sits on: white, or the system's dark grey in dark mode.
struct MenuBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    /// The same colour, for what is filled with it: the tab bar and the outlined buttons.
    static func color(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .platformSystemGray6 : .white
    }

    var body: some View {
        Self.color(colorScheme)
    }
}
