import SwiftUI

/// Places the Play tab's three parts, in this order: the logo, the page's options (its pickers, if
/// it has any) and its buttons, for the arrangement (`MenuArrangement`).
///
/// The layout fills the Play tab's space from its top leading corner. Flat, the options sit over
/// the buttons, a fixed gap apart, and the logo over or beside the two, as one group in the middle
/// of the space. Partly folded, each part goes in a half:
///
/// - held like a book, the logo in the middle of the left half, the options and the buttons in the
///   middle of the right;
/// - held like a laptop, the logo in the middle of the top half with the options beside it, and the
///   buttons alone in the middle of the bottom half, under the thumbs. Where the options would not
///   fit beside the logo, they go over the buttons, as held like a book.
///
/// A part taller than its half starts at the half's top, and the layout grows to hold it, for the
/// page to scroll: Apple keeps controls off the fold, but lets what scrolls pass over it.
///
/// Up and down, a part is in the optical middle of the screen, not of the space: where the space
/// runs up to a bar at the top or the bottom of the screen, as if it ran on to the screen's edge,
/// though nothing goes under the bar. The eye measures from the screen's edges, and the bars are a
/// few light buttons; in the middle of the space under the top bar, the logo looked low.
nonisolated struct MenuLayout: Layout {
    let arrangement: MenuArrangement
    /// The Play tab's space, which the folded arrangement fills.
    let size: CGSize
    /// How far the screen goes on above the space: the top bar, and the status bar where it is on
    /// top; on the Mac, the window's toolbar, with the tabs.
    let above: CGFloat
    /// How far the screen goes on below the space: the tab bar, where it is at the bottom.
    let below: CGFloat
    /// `MenuScale`, by which the gaps grow.
    let scale: CGFloat
    /// The logo is full size, as on the main menu, with more room around it.
    let logoIsFull: Bool

    /// The narrowest the options are drawn beside the logo, on a phone: an iPhone SE's.
    static let narrowestOptionsBeside: CGFloat = 280

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bottom = frames(of: subviews).map(\.maxY).max() ?? 0
        return CGSize(width: size.width, height: max(size.height, bottom + MenuFold.margins.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(of: subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    // MARK: - Where the parts go

    /// The logo's, the options' and the buttons' frames, from the layout's top leading corner.
    private func frames(of subviews: Subviews) -> [CGRect] {
        guard subviews.count == 3 else { return [] }
        let (logo, options, buttons) = (subviews[0], subviews[1], subviews[2])
        let margins = MenuFold.margins
        // Not `insetBy`, which makes a null rectangle, at infinity, of a space narrower than the
        // margins: as the space is first laid out, it can be.
        let whole = CGRect(
            x: margins.width, y: margins.height,
            width: max(size.width - 2 * margins.width, 0), height: max(size.height - 2 * margins.height, 0))
        switch arrangement {
        case .stacked:
            let logoSize = Self.size(of: logo, width: whole.width)
            let page = Page(options, buttons, width: whole.width, gap: optionsGap)
            let gap = (logoIsFull ? 56 : 30) * scale
            let group = centred(
                CGSize(width: max(logoSize.width, page.size.width), height: logoSize.height + gap + page.size.height),
                in: whole)
            return [CGRect(origin: CGPoint(x: group.midX - logoSize.width / 2, y: group.minY), size: logoSize)]
                + page.frames(at: CGPoint(x: group.midX - page.size.width / 2, y: group.minY + logoSize.height + gap))
        case .sideBySide:
            let logoSize = Self.size(of: logo, width: whole.width)
            let page = Page(options, buttons, width: whole.width - logoSize.width - besideGap, gap: optionsGap)
            let group = centred(
                CGSize(width: logoSize.width + besideGap + page.size.width, height: max(logoSize.height, page.size.height)),
                in: whole)
            // The shorter of the two moves, inside the taller one's height.
            let logoUp = logoSize.height < page.size.height ? logoLift : 0
            let pageDown = logoLift - logoUp
            return [CGRect(origin: CGPoint(x: group.minX, y: group.midY - logoSize.height / 2 - logoUp), size: logoSize)]
                + page.frames(at: CGPoint(
                    x: group.maxX - page.size.width, y: group.midY - page.size.height / 2 + pageDown))
        case .folded(let fold):
            let halves = fold.halves(in: size)
            let logoSize = Self.size(of: logo, width: halves.before.width)
            if !fold.isVertical, let beside = optionsBeside(options, logo: logoSize, in: halves.before) {
                return beside + [centred(Self.size(of: buttons, width: halves.after.width), in: halves.after)]
            }
            let page = Page(options, buttons, width: halves.after.width, gap: optionsGap)
            return [centred(logoSize, in: halves.before)]
                + page.frames(at: centred(page.size, in: halves.after).origin)
        }
    }

    /// Held like a laptop: the options at the far side of the top half, and the logo in the middle
    /// of the room left beside them, as far from the screen's edge as from the options; the two in
    /// the middle of the half's height. Nil if the page has no options, or they would be narrower
    /// than on any phone.
    private func optionsBeside(_ options: LayoutSubview, logo: CGSize, in half: CGRect) -> [CGRect]? {
        let edge = half.minX - MenuFold.margins.width
        let width = half.maxX - edge - logo.width - 2 * logoClearance
        guard width >= Self.narrowestOptionsBeside * scale else { return nil }
        let optionsSize = Self.size(of: options, width: width)
        guard optionsSize.height > 0.5 else { return nil }
        let row = centred(CGSize(width: half.width, height: max(logo.height, optionsSize.height)), in: half)
        let optionsLeft = row.maxX - optionsSize.width
        return [
            CGRect(
                origin: CGPoint(x: (edge + optionsLeft - logo.width) / 2, y: row.midY - logo.height / 2),
                size: logo),
            CGRect(origin: CGPoint(x: optionsLeft, y: row.midY - optionsSize.height / 2), size: optionsSize),
        ]
    }

    /// Held like a laptop, the least room either side of the logo beside the options.
    private var logoClearance: CGFloat { 48 * scale }

    /// How much of the spare height goes above a part, the rest below: its optical middle. Where
    /// the space is upright, 40%: with as much above as below the menu looked low, the buttons
    /// being heavier than the logo, and Sawyer moved it up from 45% in December 2026. Where it is
    /// wide, and the logo is beside the buttons rather than over them, half: there 45% looked high.
    private var spareAbove: CGFloat {
        size.width > size.height ? 0.5 : 0.4
    }

    /// A part of `size` in the middle of `region` across, and up and down at the optical middle
    /// of the screen (`spareAbove`), with the region running on to the screen's edge where it runs
    /// to a bar; but with at least `leastSpareBeside` of the region's spare height on either side of
    /// it, so as not to be pressed against a bar. From the region's top if it is taller.
    private func centred(_ part: CGSize, in region: CGRect) -> CGRect {
        let spare = max(region.height - part.height, 0)
        let margin = MenuFold.margins.height
        let top = region.minY <= margin ? region.minY - margin - above : region.minY
        let bottom = region.maxY >= size.height - margin ? region.maxY + margin + below : region.maxY
        let middle = top + (bottom - top - part.height) * spareAbove - region.minY
        let least = spare * Self.leastSpareBeside
        let gap = min(max(middle, least), spare - least)
        return CGRect(origin: CGPoint(x: region.midX - part.width / 2, y: region.minY + gap), size: part)
    }

    /// The least share of a part's spare height kept on either side of it (`centred`). A third, but
    /// a sixth on the Mac, where every bar is at the top (the window's toolbar, with the tabs, and
    /// the top bar) and none at the bottom: with a third the menu sat below the window's middle.
    private static var leastSpareBeside: CGFloat {
        #if os(macOS)
        1 / 6
        #else
        1 / 3
        #endif
    }

    /// Between the options and the buttons, as on a phone.
    private var optionsGap: CGFloat { 28 * scale }

    /// Between the logo and what is beside it.
    private var besideGap: CGFloat { (logoIsFull ? 72 : 56) * scale }

    /// How far above the page's middle the logo's is, beside it. The king's picture has more empty
    /// space over the king than the title has under its letters, so with the two frames' middles
    /// level the logo looked lower than the buttons. Lifted by this, the logo's middle as seen is
    /// level with the buttons', or a touch above, which looks right where level does not.
    private var logoLift: CGFloat { 6 * scale }

    private static func size(of subview: LayoutSubview, width: CGFloat) -> CGSize {
        subview.sizeThatFits(ProposedViewSize(width: max(width, 0), height: nil))
    }
}

/// A page under or beside the logo: its options over its buttons, a gap apart if it has options.
nonisolated private struct Page {
    let options: CGSize
    let buttons: CGSize
    let gap: CGFloat

    init(_ options: LayoutSubview, _ buttons: LayoutSubview, width: CGFloat, gap: CGFloat) {
        let proposal = ProposedViewSize(width: max(width, 0), height: nil)
        self.options = options.sizeThatFits(proposal)
        self.buttons = buttons.sizeThatFits(proposal)
        self.gap = self.options.height > 0.5 ? gap : 0
    }

    var size: CGSize {
        CGSize(width: max(options.width, buttons.width), height: options.height + gap + buttons.height)
    }

    func frames(at origin: CGPoint) -> [CGRect] {
        [
            CGRect(origin: CGPoint(x: origin.x + (size.width - options.width) / 2, y: origin.y), size: options),
            CGRect(
                origin: CGPoint(x: origin.x + (size.width - buttons.width) / 2, y: origin.y + options.height + gap),
                size: buttons),
        ]
    }
}
