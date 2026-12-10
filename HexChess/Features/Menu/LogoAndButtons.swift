import SwiftUI

/// The logo, the page's options and its buttons in one layout (`MenuLayout`), a gap apart that
/// grows with `menuScale`, or either side of a fold.
struct LogoAndButtons<Header: View, Options: View, Buttons: View>: View {
    let arrangement: MenuArrangement
    /// The Play tab's space, which the layout fills.
    let size: CGSize
    /// How far the screen goes on above and below the space (`MenuLayout`).
    let beyond: (above: CGFloat, below: CGFloat)
    /// The logo is full size, as on the main menu.
    let logoIsFull: Bool
    @ViewBuilder let header: Header
    @ViewBuilder let options: Options
    @ViewBuilder let buttons: Buttons

    @Environment(\.menuScale) private var scale

    var body: some View {
        MenuLayout(
            arrangement: arrangement, size: size, above: beyond.above, below: beyond.below,
            scale: scale, logoIsFull: logoIsFull
        ) {
            // The king and the title stand off the page on the buttons' shadow, one for both.
            header
                .standsOffPage(scale: scale)
            // Each a stack of its own, where the page going out lies over the one coming in
            // (`MenuMorph`), and an empty one where the page has no options.
            MenuPageStack { options }
                .frame(maxWidth: MenuButtonLabel.width * scale)
            MenuPageStack { buttons }
                .frame(maxWidth: MenuButtonLabel.width * scale)
                .buttonStyle(MenuButtonPressStyle())
                // One shadow for them all, cast by the pages together: while a page turns, two
                // shapes in one place (`MenuMorph`) cast one, not two.
                .standsOffPage(scale: scale)
        }
    }
}

private extension View {
    /// What the menu's buttons and logo stand off the page on: a soft shadow, as the game-over
    /// card's, but lighter and closer (Sawyer, December 2026). The card's own, under three buttons
    /// a row apart, pooled into a grey cloud between the rows. The compositing group makes it one
    /// shadow of the whole, not one per piece. Fainter than it was, at 0.12 too dark (Sawyer,
    /// December 2026).
    func standsOffPage(scale: CGFloat) -> some View {
        compositingGroup()
            .shadow(color: .black.opacity(0.06), radius: 12 * scale, y: 4 * scale)
    }
}

/// The pages on screen, one over the other, centred, the size of the one marked to size it
/// (`SizesMenuPage`): while a page turns into the next, the layout moves from the old page's size
/// to the new one's with the turn, not when the old page goes.
struct MenuPageStack: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.filter { $0[SizesMenuPage.self] }.reduce(CGSize.zero) { size, subview in
            let fit = subview.sizeThatFits(proposal)
            return CGSize(width: max(size.width, fit.width), height: max(size.height, fit.height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
        }
    }
}

/// Marks the page a `MenuPageStack` takes its size from.
nonisolated struct SizesMenuPage: LayoutValueKey {
    static let defaultValue = true
}
