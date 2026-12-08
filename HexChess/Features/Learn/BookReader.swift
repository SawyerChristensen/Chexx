import SwiftUI

#if os(macOS)
/// The rules on the Mac, as Books shows a book there: one page, or two facing pages, slid sideways
/// a page at a time by a swipe or a click towards either side (the arrow keys and the toolbar's
/// arrows are `TurnButtons`'), so that two pages on screen move on to show the second and the next.
/// A screen at a time, a swipe sideways had to carry the reader past a whole page they had not
/// read. On an iPad and an iPhone Duo the pages curl over (`CurlReader`). In a window taller than
/// it is wide, the pages scroll instead (`ScrollReader`).
///
/// The reader keeps its place (`bookmark`, the first page on screen) as the window is resized: the
/// same pages move to their new places (`BookLayout`), and the screen that shows the bookmark comes
/// up. A swipe slides a page on from the bookmark (`BookPaging`), so the bookmark keeps up with the
/// pages as they move: a swipe that catches them still sliding goes on from the page they were
/// sliding to, and a drag that carries them past a page's place goes on from there. Kept only at
/// rest, it held every swipe until then to the page after the one the first began on, a wall a
/// reader swiping on quickly kept running into.
@available(macOS 15, *)
struct BookReader: View {
    let geometry: BookGeometry
    /// The first page on screen: where the reader is, and the page a swipe slides on from. While
    /// the pages slide, the page they are bringing up.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader turns to it and clears it.
    @Binding var request: RulesPage?

    @State private var position = ScrollPosition(idType: Int.self)
    /// Whether the reader is dragging the pages, they are sliding to a page, or they are at rest.
    @State private var phase = ScrollPhase.idle
    /// Whether the pages, sliding to a page, move on towards the end of the book or back.
    @State private var slidesOn = true
    /// How many times each page has left the screen (`pageVisit`).
    @State private var visits: [Int: Int] = [:]
    @Environment(\.layoutDirection) private var layoutDirection

    /// In Arabic and Hebrew the book opens from the right, and its pages turn the other way.
    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }

    var body: some View {
        ScrollView(.horizontal) {
            BookLayout(geometry: geometry) {
                ForEach(RulesPage.allCases) { page in
                    RulesPageView(page: page, isPaged: true)
                        .environment(\.pageVisit, visits[page.rawValue, default: 0])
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
        .onScrollPhaseChange { oldPhase, newPhase, context in
            phase = newPhase
            follow(from: oldPhase, to: newPhase, at: context.geometry.contentOffset.x)
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { old, new in
            follow(from: old, to: new)
        }
        .onScrollGeometryChange(for: [Int].self) { geometry.pages(seenAt: $0.contentOffset.x) } action: { old, new in
            // A page wholly out of sight starts again: slid back to, its pieces are where they started.
            for page in old where !new.contains(page) {
                visits[page, default: 0] += 1
            }
        }
        .onChange(of: geometry) {
            show(bookmark, animated: false)
        }
        .onChange(of: request) {
            guard let request else { return }
            self.request = nil
            // A page a turn away slides on, as the arrows turn it; one further off comes up at
            // once, as the column jumps: pages rushing past unread were too much to watch (Sawyer,
            // December 2026).
            let isNear = abs(request.rawValue - bookmark) <= geometry.arrangement.pagesPerScreen
            show(request.rawValue, animated: isNear)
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

    // MARK: - Keeping place

    /// As the pages start and stop: at rest, the first page on screen; a swipe that catches them
    /// sliding to a page, the bookmark brought to that page, for the swipe to slide on from.
    private func follow(from old: ScrollPhase, to new: ScrollPhase, at offset: CGFloat) {
        if new == .idle {
            keepPlace(at: offset)
        } else if new == .tracking || new == .interacting, old == .decelerating || old == .animating {
            bookmark = geometry.page(slidingTowards: offset, on: slidesOn)
        }
    }

    /// As the pages move: which way they slide to a page; and, dragged past a page's place, the
    /// bookmark brought to it, so that letting go slides on from there rather than back.
    private func follow(from old: CGFloat, to new: CGFloat) {
        guard new != old else { return }
        let on = new > old
        switch phase {
        case .decelerating, .animating:
            if slidesOn != on { slidesOn = on }
        case .interacting:
            let page = geometry.page(from: bookmark, draggedTo: new, on: on)
            if page != bookmark { bookmark = page }
        default:
            break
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

#endif

/// The pages in a row of leaves, each a page wide, which the Mac's reader slides a leaf at a time,
/// whether one page is on screen or two. Facing pages have the same margins either side of the
/// spine (`BookGeometry.gutter` is twice `margin`), so a page looks the same on either side.
/// Built for every platform, for the tests, which run on an iPhone.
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

    /// The pages any part of which is on screen with the row slid to `offset`.
    func pages(seenAt offset: CGFloat) -> [Int] {
        RulesPage.allCases.indices.filter { index in
            let page = frame(ofPage: index)
            return page.maxX > offset + 1 && page.minX < offset + size.width - 1
        }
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

    /// The page the row, slid to `offset` and moving on (`on`) or back, is sliding to: the next
    /// page's place that way.
    func page(slidingTowards offset: CGFloat, on: Bool) -> Int {
        page(at: offset, rounded: on ? .up : .down)
    }

    /// The page a swipe slides on from once the reader has dragged the row from page `bookmark`
    /// to `offset`, moving on (`on`) or back: the last page's place the drag has carried it past
    /// that way, or still `bookmark` if none.
    func page(from bookmark: Int, draggedTo offset: CGFloat, on: Bool) -> Int {
        let passed = page(at: offset, rounded: on ? .down : .up)
        let from = min(max(bookmark, 0), lastFirstPage)
        return (on ? passed > from : passed < from) ? passed : bookmark
    }

    /// The page at `offset`, rounded as `rule` says, from the first page to `lastFirstPage`. Within
    /// a fiftieth of a page of a page's place, that page: a slide that has all but arrived is there.
    private func page(at offset: CGFloat, rounded rule: FloatingPointRoundingRule) -> Int {
        guard leafSize.width > 0 else { return 0 }
        let pages = offset / leafSize.width
        let nearest = pages.rounded()
        let page = abs(pages - nearest) < 0.02 ? nearest : pages.rounded(rule)
        return min(max(Int(page), 0), lastFirstPage)
    }
}

#if os(macOS)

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
