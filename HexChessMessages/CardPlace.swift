import HexChessUI
import SwiftUI

/// Puts a card in the middle of the window rather than of its safe area, which on an iPhone Duo
/// leaves out the column the clock is in, all the way down. The card goes under the clock, moved
/// down for it where there is room; where there is none it stays in the middle of the safe area.
struct CardPlace: Layout {
    let window: TableWindow
    /// What the card keeps clear round itself, which may be beside the clock.
    let margin: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let card = subviews.first else { return }
        let size = card.sizeThatFits(ProposedViewSize(bounds.size))
        let top = (bounds.height - size.height) / 2
        // The first height it may stand at in the window's middle.
        let under = window.middle(for: size.width - 2 * margin, from: top + margin) == window.whole.middle
            ? top : max(top, window.columnDepth - margin)
        let isUnder = under + size.height <= bounds.height
        let middle = isUnder ? window.whole.middle - window.insets.leading : bounds.width / 2
        card.place(
            at: CGPoint(x: bounds.minX + middle, y: bounds.minY + (isUnder ? under : top)), anchor: .top,
            proposal: ProposedViewSize(size))
    }
}
