import SwiftUI

/// How much larger than on a phone the Play tab draws its logo, buttons, pickers and the gaps
/// between them.
///
/// The menu is laid out once, at a phone's size, and drawn larger where there is room, so every
/// page keeps its proportions on every screen: 1 on a phone and in a small Mac window, about 1.5
/// on an iPad. `PlayTab` works it out from the space it has, the same for each of its pages, and
/// hands it down; `MenuButtonLabel`, `MenuOption` and the submenus multiply their sizes by it.
enum MenuScale {
    /// The largest it gets: on a 13-inch iPad the buttons are still well inside the screen.
    static let largest: CGFloat = 1.6

    /// The scale for a page of `size`, laid out stacked or side by side. Each layout has a size at
    /// which the tallest page (single player, with a game to resume) fits with room around it; the
    /// menu grows with whichever of the width and height is shorter of it, never shrinks.
    static func scale(for size: CGSize, sideBySide: Bool) -> CGFloat {
        let comfortable = sideBySide
            ? CGSize(width: 860, height: 520)
            : CGSize(width: 440, height: 700)
        let scale = min(size.width / comfortable.width, size.height / comfortable.height)
        return min(max(scale, 1), largest)
    }
}

extension EnvironmentValues {
    /// See `MenuScale`.
    @Entry var menuScale: CGFloat = 1
}

extension VerticalAlignment {
    /// A quarter of the way down: a group aligned to it in a taller frame gets a quarter of the
    /// spare height above it and three quarters below, however tall either is. Where the Play
    /// tab's pages and the sign-in form sit when the screen is upright: a tall group in the true
    /// middle looks low.
    nonisolated private enum MenuGroup: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions.height / 4
        }
    }

    static var menuGroup: VerticalAlignment { VerticalAlignment(MenuGroup.self) }
}
