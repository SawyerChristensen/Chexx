import SwiftUI

/// How the Learn tab lays out the rules (`RulesPage`): as Apple's Books lays out a book, a page at
/// a time, turned like a book's.
///
/// - On a phone, an iPhone Duo closed, an iPad held upright or a narrow Mac window, one page; and
///   since the space stands upright, the pages scroll in one column instead (`BookGeometry.scrolls`).
/// - Where the space is wide (an iPad on its side, a wide Mac window), two facing pages.
/// - On an iPhone Duo open like a book, half way or flat, two facing pages, one each side of the
///   fold, and nothing on it: the same pages in the same places however far it is open
///   (`fold(in:)`). Held like a laptop, one page, across the fold, as when it lies flat that way.
nonisolated enum BookArrangement: Equatable {
    /// One page at a time.
    case page
    /// Two facing pages.
    case spread
    /// Two facing pages, either side of the fold: the band to keep clear, in the tab's space.
    case folded(band: CGRect)

    /// The narrowest each of two facing pages can be.
    static let narrowestFacingPage: CGFloat = 330

    /// The arrangement for a space of `size`, given the band where its screen folds, if it does
    /// (`fold(in:)`).
    init(size: CGSize, fold band: CGRect?) {
        if let band, let fold = MenuFold(band: band, in: size), fold.isVertical {
            self = .folded(band: band)
        } else if size.width > size.height,
                  size.width >= 2 * (Self.narrowestFacingPage + BookGeometry.margin) + BookGeometry.gutter {
            self = .spread
        } else {
            self = .page
        }
    }

    /// How many pages a screen shows.
    var pagesPerScreen: Int {
        switch self {
        case .page: 1
        case .spread, .folded: 2
        }
    }

    /// The band where the screen `space` is on folds, in `space`'s coordinates, whether the device
    /// is partly open or flat: lying flat, an iPhone Duo still has its hinge there, and the pages
    /// keep their places as it opens and closes. `MenuFold.band(in:)` asks only while it is partly
    /// open, as the Play tab parts only then.
    static func fold(in space: GeometryProxy) -> CGRect? {
        guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
        let bounds = CGRect(origin: .zero, size: space.size)
        return space.reservedRegions(kind: .division, options: .includeInactive)
            .first { $0.frame.intersects(bounds) }?
            .frame
    }
}

/// Where each page of the rules goes, for an arrangement and a space.
///
/// The book (`bookFrame`) is one page, or two facing pages that mirror each other about the spine
/// between them: the middle of the space, or the fold. A page's text sits in its half, clear of the
/// spine and the space's edges, no wider than a readable line. Slid sideways a screen at a time, as
/// on the Mac, the screens lie in a row, each as wide as the space, from its top leading corner:
/// screen *n* holds page *n*, or pages 2*n* and 2*n* + 1 facing each other.
nonisolated struct BookGeometry: Equatable {
    let arrangement: BookArrangement
    /// The Learn tab's space, under its top bar.
    let size: CGSize
    /// The widest a page's text is drawn: a readable line at the reader's text size.
    let readableWidth: CGFloat
    /// How tall each piece's diagram is drawn on its page, the same on all six, so that they match
    /// from page to page (`pictureHeight(belowText:)`); nil until the pages are measured.
    var pictureHeight: CGFloat?

    /// Between a page's text and the space's leading or trailing edge.
    static let margin: CGFloat = 24
    /// Down the spine of two facing pages where the screen does not fold: half on each page.
    static let gutter: CGFloat = 48
    /// Between a page's text and the fold's band, which brings margins of its own.
    static let foldMargin: CGFloat = 12
    /// Above and below a page's text.
    static let topMargin: CGFloat = 8
    static let bottomMargin: CGFloat = 4
    /// Between the column and the space's edges, where the pages scroll.
    static let columnMargin: CGFloat = 16

    /// The height for the pieces' diagrams, given how tall the longest of the pieces' pages is
    /// without its diagram, its number included: what that leaves of a page, no taller than a page
    /// is wide (a diagram is about as wide as it is tall). Nil if nothing is measured yet.
    func pictureHeight(belowText tallest: CGFloat) -> CGFloat? {
        guard tallest > 0 else { return nil }
        let column = column(onLeaf: 0)
        // A point to spare, so that the longest text still fits beside its diagram once laid out.
        return min(max(column.height - tallest - 1, 0), column.width)
    }

    /// Whether the space has a size yet. SwiftUI first lays the tab out in none at all, which is
    /// neither upright nor wide: nothing is drawn for it (`LearnBook`).
    var isLaidOut: Bool {
        size.width > 0 && size.height > 0
    }

    /// Whether the pages scroll in one column (`ScrollReader`) rather than turn: where the space
    /// stands upright with room for one page, as Books, set to Scroll, shows a book on a phone.
    var scrolls: Bool {
        arrangement == .page && size.height > size.width
    }

    /// Where two facing pages meet, across the space, and how wide the strip down it that has
    /// nothing on it is: the middle where the screen does not fold, the fold where it does. Nil for
    /// a page alone.
    var spine: (x: CGFloat, clear: CGFloat)? {
        switch arrangement {
        case .page: nil
        case .spread: (size.width / 2, Self.gutter)
        case .folded(let band): (band.midX, band.width + 2 * Self.foldMargin)
        }
    }

    /// The book in the space: all of it for a page alone; for facing pages, as far either side of
    /// the spine as the nearer edge allows, so that the two are alike.
    var bookFrame: CGRect {
        guard let spine else { return CGRect(origin: .zero, size: size) }
        let half = max(min(spine.x, size.width - spine.x), 0)
        return CGRect(x: spine.x - half, y: 0, width: 2 * half, height: size.height)
    }

    /// One page of the book: the leaf that turns.
    var leafSize: CGSize {
        CGSize(width: bookFrame.width / CGFloat(arrangement.pagesPerScreen), height: size.height)
    }

    /// Where the text goes on the leaf at `position` on a screen (0 for the first, 1 for the page
    /// facing it), from the leaf's top leading corner: clear of the space's edge and the spine, as
    /// wide as a readable line at most, in the middle of what is left.
    func column(onLeaf position: Int) -> CGRect {
        let leaf = leafSize
        var leading = Self.margin, trailing = Self.margin
        if let spine {
            if position == 0 { trailing = spine.clear / 2 } else { leading = spine.clear / 2 }
        }
        let room = max(leaf.width - leading - trailing, 0)
        let width = min(room, readableWidth)
        let height = max(leaf.height - Self.topMargin - Self.bottomMargin, 0)
        return CGRect(x: leading + (room - width) / 2, y: Self.topMargin, width: width, height: height)
    }

    /// The text of the pages on one screen, in the space: one, or two facing.
    var slots: [CGRect] {
        (0..<arrangement.pagesPerScreen).map { position in
            column(onLeaf: position)
                .offsetBy(dx: bookFrame.minX + CGFloat(position) * leafSize.width, dy: 0)
        }
    }

    /// The screen that shows page `index`.
    func screen(of index: Int) -> Int {
        index / arrangement.pagesPerScreen
    }

    /// The first page that screen `screen` shows.
    func firstPage(on screen: Int) -> Int {
        screen * arrangement.pagesPerScreen
    }

    /// The first page of the screen `count` screens on from the one that shows page `index`, or
    /// back if `count` is negative; nil past either end of the book.
    func firstPage(turning count: Int, from index: Int) -> Int? {
        let screen = screen(of: index) + count
        guard count != 0, screen >= 0, screen < screens(for: RulesPage.allCases.count) else { return nil }
        return firstPage(on: screen)
    }

    /// How many screens hold `pageCount` pages.
    func screens(for pageCount: Int) -> Int {
        let perScreen = arrangement.pagesPerScreen
        return (pageCount + perScreen - 1) / perScreen
    }

    /// How far along the row screen `screen` starts.
    func offset(of screen: Int) -> CGFloat {
        CGFloat(screen) * size.width
    }

    /// Page `index`'s frame in the row of screens.
    func frame(ofPage index: Int) -> CGRect {
        let slots = slots
        return slots[index % slots.count].offsetBy(dx: offset(of: screen(of: index)), dy: 0)
    }
}
