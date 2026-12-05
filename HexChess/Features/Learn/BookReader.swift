#if os(macOS)
import SwiftUI

/// The rules on the Mac, as Books shows a book there: one page, or two facing pages, slid sideways
/// a page at a time by a swipe or a click towards either side (the arrow keys and the toolbar's
/// arrows are `TurnButtons`'), so that two pages on screen move on to show the second and the next.
/// A screen at a time, a swipe sideways had to carry the reader past a whole page they had not
/// read. On an iPad and an iPhone Duo the pages curl over (`CurlReader`). In a window taller than
/// it is wide, the pages scroll instead (`ScrollReader`).
///
/// The reader keeps its place (`bookmark`, the first page on screen) as the window is resized: the
/// same pages move to their new places (`BookLayout`), and the screen that shows the bookmark comes
/// up.
@available(macOS 15, *)
struct BookReader: View {
    let geometry: BookGeometry
    /// The first page on screen: where the reader is.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader turns to it and clears it.
    @Binding var request: RulesPage?

    @State private var position = ScrollPosition(idType: Int.self)
    @Environment(\.layoutDirection) private var layoutDirection

    /// In Arabic and Hebrew the book opens from the right, and its pages turn the other way.
    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }

    var body: some View {
        ScrollView(.horizontal) {
            BookLayout(geometry: geometry) {
                ForEach(RulesPage.allCases) { page in
                    RulesPageView(page: page, isPaged: true)
                }
            }
            // From one page to two and back, the pages glide to their new places.
            .animation(.smooth, value: geometry.arrangement)
        }
        .scrollPosition($position)
        .scrollTargetBehavior(
            BookPaging(
                heldAt: geometry.offset(ofFirstPage: bookmark), step: geometry.leafSize.width,
                end: geometry.offset(ofFirstPage: geometry.lastFirstPage)))
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, phase, context in
            if phase == .idle { keepPlace(at: context.geometry.contentOffset.x) }
        }
        .onChange(of: geometry) {
            show(bookmark, animated: false)
        }
        .onChange(of: request) {
            guard let request else { return }
            self.request = nil
            show(request.rawValue, animated: true)
        }
        .onTapGesture(coordinateSpace: .local) { location in
            turnTowards(location)
        }
        .onAppear {
            show(bookmark, animated: false)
        }
    }

    // MARK: - Turning

    /// A click in the side of the window towards which the reader wants to go: the leading part
    /// goes back, the trailing part on, and the middle does nothing.
    private func turnTowards(_ location: CGPoint) {
        guard geometry.size.width > 0 else { return }
        // The click's place is measured from the left whatever the language.
        let fromLeft = location.x / geometry.size.width
        let across = isRightToLeft ? 1 - fromLeft : fromLeft
        if across < 0.4 {
            turn(by: -1)
        } else if across > 0.6 {
            turn(by: 1)
        }
    }

    /// Slides `pages` pages on, or back if negative; ignored at either end of the book.
    private func turn(by pages: Int) {
        guard let page = geometry.firstPage(sliding: pages, from: bookmark) else { return }
        show(page, animated: true)
    }

    /// Brings page `index` up first on screen, or near the end the book's last pages.
    private func show(_ index: Int, animated: Bool) {
        let move = {
            bookmark = index
            position.scrollTo(x: geometry.offset(ofFirstPage: index))
        }
        if animated {
            withAnimation(.smooth, move)
        } else {
            move()
        }
    }

    /// Once the reader stops sliding: the first page now on screen. At the end of the book, where
    /// a bookmark on the last page shows it second, the bookmark stays, so that going from two
    /// pages to one and back returns to the same page.
    private func keepPlace(at offset: CGFloat) {
        let first = geometry.firstPage(at: offset)
        if geometry.firstPage(at: geometry.offset(ofFirstPage: bookmark)) != first {
            bookmark = first
        }
    }
}

/// The pages in a row of leaves, each a page wide, which the Mac's reader slides a leaf at a time,
/// whether one page is on screen or two. Facing pages have the same margins either side of the
/// spine (`BookGeometry.gutter` is twice `margin`), so a page looks the same on either side.
extension BookGeometry {
    /// The last page that can be first on screen: the one that brings the book's last page to the
    /// end of the screen.
    var lastFirstPage: Int {
        max(RulesPage.allCases.count - arrangement.pagesPerScreen, 0)
    }

    /// How far the row is slid to show page `index` first, or no further than `lastFirstPage`.
    func offset(ofFirstPage index: Int) -> CGFloat {
        CGFloat(min(max(index, 0), lastFirstPage)) * leafSize.width
    }

    /// The first page on screen with the row slid to `offset`.
    func firstPage(at offset: CGFloat) -> Int {
        guard leafSize.width > 0 else { return 0 }
        return min(max(Int((offset / leafSize.width).rounded()), 0), lastFirstPage)
    }

    /// The first page on screen `count` pages on from where the reader is, page `index` first, or
    /// back if `count` is negative; nil past either end of the book.
    func firstPage(sliding count: Int, from index: Int) -> Int? {
        let from = min(max(index, 0), lastFirstPage)
        let page = from + count
        guard count != 0, page >= 0, page <= lastFirstPage else { return nil }
        return page
    }
}

/// Places the pages in a row, one page or two facing pages to a screen (`BookGeometry`), and ends
/// it with the last page, so that the reader stops there. One layout however wide the window, so
/// that resizing it moves the same pages to their new places rather than building new ones.
nonisolated struct BookLayout: Layout {
    let geometry: BookGeometry

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = CGFloat(subviews.count) * geometry.leafSize.width
        return CGSize(width: max(width, geometry.size.width), height: geometry.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, page) in subviews.enumerated() {
            let frame = geometry.frame(ofPage: index)
            page.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }
}

/// Slides a page at a time, and however hard the swipe, one page, as one leaf of a book turns:
/// sliding freely lets a fast swipe skip pages.
nonisolated struct BookPaging: ScrollTargetBehavior {
    /// How far the pages are slid at the reader's place, the page a swipe slides from.
    let heldAt: CGFloat
    /// A page's width, how far one swipe slides.
    let step: CGFloat
    /// The furthest the pages slide, with the book's last page at the end of the screen.
    let end: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard step > 0 else { return }
        // Where the swipe would carry the pages, its speed included: a fifth of a page is enough.
        let moved = target.rect.minX - heldAt
        let pages: CGFloat = abs(moved) < step / 5 ? 0 : (moved > 0 ? 1 : -1)
        target.rect.origin.x = min(max(heldAt + pages * step, 0), end)
    }
}
#endif
