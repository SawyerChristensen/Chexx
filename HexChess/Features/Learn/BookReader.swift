import SwiftUI
import HexChessUI

#if os(macOS)
/// The rules on the Mac, as Books shows a book there: one page, or two facing pages, slid sideways
/// a page at a time by a swipe or a click towards either side (the arrow keys and the toolbar's
/// arrows are `TurnButtons`'), so that two pages on screen move on to show the second and the next.
/// A screen at a time, a swipe sideways had to carry the reader past a whole page they had not
/// read. On an iPad and an iPhone Duo the pages curl over (`CurlReader`). In a window taller than
/// it is wide, the pages scroll instead (`ScrollReader`).
///
/// Each page is a leaf of the scroll view's row, a scroll target, and the system slides the row a
/// leaf at a time however hard the swipe (`viewAligned`, `alwaysByOne`), with the Mac's own feel for
/// a trackpad's flick and its momentum. A paging of the app's own, which the scroll view hands only
/// where the fingers lifted, with no speed, turned no page for a flick and ate or reversed a swipe
/// that caught the pages still sliding (Sawyer, December 2026: hard to swipe back and forth).
///
/// The reader keeps its place (`bookmark`, the first page on screen) as the window is resized: the
/// same pages move to their new places (`BookLayout`), and the screen that shows the bookmark comes
/// up.
@available(macOS 15, *)
struct BookReader: View {
    let geometry: BookGeometry
    /// The first page on screen: where the reader is, kept once the pages come to rest. While they
    /// slide to a page the reader turned to, that page.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader turns to it and clears it.
    @Binding var request: RulesPage?

    @State private var position = ScrollPosition(idType: Int.self)
    /// How many times each page has left the screen (`pageVisit`).
    @State private var visits: [Int: Int] = [:]
    @Environment(\.layoutDirection) private var layoutDirection
    @ReducesMotion private var reducesMotion: Bool

    /// In Arabic and Hebrew the book opens from the right, and its pages turn the other way.
    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }

    var body: some View {
        ScrollView(.horizontal) {
            BookLayout(geometry: geometry) {
                ForEach(RulesPage.allCases) { page in
                    leaf(page)
                }
            }
            // Each leaf a place the row comes to rest.
            .scrollTargetLayout()
            // From one page to two and back, the pages glide to their new places.
            .animation(.smooth, value: geometry.arrangement)
        }
        .scrollPosition($position)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, phase, context in
            if phase == .idle { keepPlace(at: context.geometry.contentOffset.x) }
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

    /// Page `page` on its leaf, its text where it goes on a leaf at its place on a screen: the
    /// whole leaf is the scroll target, so that the row comes to rest with a leaf's edge, not the
    /// text's, at the edge of the window.
    private func leaf(_ page: RulesPage) -> some View {
        let column = geometry.column(onLeaf: page.rawValue % geometry.arrangement.pagesPerScreen)
        return RulesPageView(page: page, isPaged: true)
            .environment(\.pageVisit, visits[page.rawValue, default: 0])
            .frame(width: column.width, height: column.height)
            .padding(.leading, column.minX)
            .padding(.top, column.minY)
            .frame(width: geometry.leafSize.width, height: geometry.leafSize.height, alignment: .topLeading)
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
        if animated, !reducesMotion {
            withAnimation(.smooth, move)
        } else {
            move()
        }
    }

    // MARK: - Keeping place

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
}

#if os(macOS)

/// Places the pages' leaves in a row, one page or two facing pages to a screen (`BookGeometry`), and
/// ends it with the last page, so that the reader stops there. One layout however wide the window, so
/// that resizing it moves the same pages to their new places rather than building new ones.
nonisolated struct BookLayout: Layout {
    let geometry: BookGeometry

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = CGFloat(subviews.count) * geometry.leafSize.width
        return CGSize(width: max(width, geometry.size.width), height: geometry.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let leaf = geometry.leafSize
        for (index, page) in subviews.enumerated() {
            page.place(
                at: CGPoint(x: bounds.minX + geometry.bookFrame.minX + CGFloat(index) * leaf.width, y: bounds.minY),
                proposal: ProposedViewSize(leaf))
        }
    }
}

#endif
