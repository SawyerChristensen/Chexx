#if os(iOS)
import HexChessUI
import SwiftUI
import UIKit

/// The rules turned a leaf at a time, as Apple's Books can turn them on an iPhone and an iPad
/// (Curl, in its Themes & Settings; its default is Slide, `SlideReader`): the page curls over under
/// the reader's finger, or at a tap in the outer part of either side (`UIPageViewController`'s page
/// curl). `LearnBook.pageTurn` chooses it, where the pages turn rather than scroll. One page alone
/// is bound at its leading edge; two facing pages meet at the spine (`BookGeometry.spine`), which on
/// an iPhone Duo open like a book is the fold: the leaf curls over it and lies down on the other
/// side, the next page printed on its back.
///
/// VoiceOver's three-finger swipe turns too, and the table of contents turns straight to a page (the
/// arrow keys are `TurnButtons`'). On the Mac, Books slides its pages, as `BookReader` does.
///
/// The leaves are as tall as the tab's space, and past it by `bleed`: on an iPhone Duo, where
/// nothing lies across the top or the bottom of the screen, from the top of the screen to the
/// bottom, so that the whole sheet curls over rather than a band across the middle of it.
struct CurlReader: View {
    let geometry: BookGeometry
    /// How far past the top and the bottom of the tab's space the leaves run (`LearnBook.bleed`);
    /// the text stays where it is.
    let bleed: EdgeInsets
    /// The first page on screen: where the reader is.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader turns to it and clears it.
    @Binding var request: RulesPage?

    @ReducesMotion private var reducesMotion: Bool

    var body: some View {
        let book = geometry.bookFrame
        CurlBook(geometry: geometry, topBleed: bleed.top, isStill: reducesMotion, bookmark: $bookmark)
            // The spine is set as the book is made: one page or two facing pages make a new one.
            .id(geometry.arrangement.pagesPerScreen)
            .transition(.opacity)
            .frame(width: book.width, height: book.height + bleed.top + bleed.bottom)
            .padding(.leading, book.minX)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, -bleed.top)
            .padding(.bottom, -bleed.bottom)
            // From one page to two facing pages and back, one book fades into the other.
            .animation(.smooth, value: geometry.arrangement.pagesPerScreen)
            .onChange(of: request) {
                guard let request else { return }
                self.request = nil
                bookmark = request.rawValue
            }
            .accessibilityScrollAction { edge in
                turn(by: edge == .trailing ? 1 : edge == .leading ? -1 : 0)
            }
    }

    /// Turns `screens` screens on, or back if negative; ignored at either end of the book.
    private func turn(by screens: Int) {
        guard let page = geometry.firstPage(turning: screens, from: bookmark) else { return }
        bookmark = page
        AccessibilityNotification.PageScrolled("\(page + 1) / \(RulesPage.allCases.count)").post()
    }
}

/// The page curl itself: a `UIPageViewController` whose leaves are the pages of the rules, turned to
/// the screen that shows `bookmark` and setting it as the reader turns.
private struct CurlBook: UIViewControllerRepresentable {
    let geometry: BookGeometry
    /// How far above the tab's space a leaf starts (`CurlReader.bleed`).
    let topBleed: CGFloat
    /// With less motion a page asked for is there at once; one under the finger still curls.
    let isStill: Bool
    @Binding var bookmark: Int

    func makeCoordinator() -> Leaves {
        Leaves(geometry: geometry, topBleed: topBleed, bookmark: $bookmark)
    }

    /// The page curl is bound at the left whatever the language. A book in Arabic or Hebrew is bound
    /// at the right and turns the other way: the whole book is drawn mirrored, and each page's print
    /// mirrored back (`LeafPage`).
    private static func isMirrored(_ context: Context) -> Bool {
        context.environment.layoutDirection == .rightToLeft
    }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let facing = geometry.arrangement.pagesPerScreen == 2
        let spine: UIPageViewController.SpineLocation = facing ? .mid : .min
        let book = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: spine.rawValue)])
        // Facing pages are printed on both sides: the back of the leaf that turns is the next page.
        // A page alone shows its own print through the back, faintly, as Books does.
        book.isDoubleSided = facing
        book.view.backgroundColor = .clear
        context.coordinator.isMirrored = Self.isMirrored(context)
        context.coordinator.typeSize = context.environment.dynamicTypeSize
        if context.coordinator.isMirrored {
            book.view.transform = CGAffineTransform(scaleX: -1, y: 1)
        }
        book.dataSource = context.coordinator
        book.delegate = context.coordinator
        // The curl's own tap turns only at the very edge; Books turns at a tap anywhere in the
        // outer part of either side.
        for gesture in book.gestureRecognizers where gesture is UITapGestureRecognizer {
            gesture.isEnabled = false
        }
        book.view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Leaves.tapped(_:))))
        context.coordinator.book = book
        context.coordinator.show(bookmark, animated: false)
        return book
    }

    func updateUIViewController(_ book: UIPageViewController, context: Context) {
        let leaves = context.coordinator
        leaves.typeSize = context.environment.dynamicTypeSize
        leaves.bookmark = $bookmark
        leaves.geometry = geometry
        leaves.topBleed = topBleed
        leaves.isStill = isStill
        leaves.show(bookmark, animated: true)
    }
}

/// The leaves of the book, made as they are first turned to and kept: what the page curl turns,
/// and what it tells when a turn is done.
private final class Leaves: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    var geometry: BookGeometry {
        didSet {
            guard geometry != oldValue else { return }
            for (index, leaf) in made { leaf.rootView = page(index) }
        }
    }
    /// How far above the tab's space a leaf starts, which the text on it moves down by.
    var topBleed: CGFloat {
        didSet {
            guard topBleed != oldValue else { return }
            for (index, leaf) in made { leaf.rootView = page(index) }
        }
    }
    var bookmark: Binding<Int>
    weak var book: UIPageViewController?
    /// Turns by itself without curling (`CurlBook.isStill`).
    var isStill = false
    /// The book is drawn mirrored, for a language read from the right (`CurlBook.isMirrored`).
    var isMirrored = false
    /// The tab's text size, which the leaves, hosted on their own, are given rather than work out
    /// again: the diagrams are sized for text exactly this size (`BookGeometry.pictureHeight`).
    var typeSize = DynamicTypeSize.large {
        didSet {
            guard typeSize != oldValue else { return }
            for (index, leaf) in made { leaf.rootView = page(index) }
        }
    }

    private var made: [Int: Leaf] = [:]
    /// How many times each page has left the screen (`pageVisit`).
    private var visits: [Int: Int] = [:]
    /// A turn the reader asked for is under way; another waits for it.
    private var isTurning = false

    init(geometry: BookGeometry, topBleed: CGFloat, bookmark: Binding<Int>) {
        self.geometry = geometry
        self.topBleed = topBleed
        self.bookmark = bookmark
    }

    private var perScreen: Int { geometry.arrangement.pagesPerScreen }

    /// The pages, and for two facing pages a blank one after the last if it would face nothing:
    /// a leaf printed on both sides needs pages in pairs.
    private var count: Int {
        let pages = RulesPage.allCases.count
        return perScreen == 2 ? pages + pages % 2 : pages
    }

    /// Turns to the screen that shows page `index`, unless it is up already.
    func show(_ index: Int, animated: Bool) {
        guard let book, !isTurning else { return }
        let shown = (book.viewControllers?.first as? Leaf)?.index
        let first = geometry.firstPage(on: geometry.screen(of: index))
        guard shown != first else { return }
        let leaves = (first..<min(first + perScreen, count)).map(leaf)
        let before = book.viewControllers ?? []
        let animated = animated && shown != nil && !isStill
        isTurning = animated
        book.setViewControllers(leaves, direction: first > (shown ?? 0) ? .forward : .reverse, animated: animated) { [weak self] _ in
            // UIKit calls this on the main thread, once the leaf has turned. The bookmark may have
            // moved on while it turned.
            guard let self else { return }
            isTurning = false
            turnedAway(before)
            show(bookmark.wrappedValue, animated: true)
        }
        if !animated { turnedAway(before) }
    }

    /// Of `leaves`, those no longer on screen start again, out of sight: turned back to, their
    /// pieces are where they started.
    private func turnedAway(_ leaves: [UIViewController]) {
        let shown = Set((book?.viewControllers ?? []).compactMap { ($0 as? Leaf)?.index })
        for case let leaf as Leaf in leaves where !shown.contains(leaf.index) {
            visits[leaf.index, default: 0] += 1
            leaf.rootView = page(leaf.index)
        }
    }

    /// A tap in the outer third of either side of the book turns back or on, as in Books; the
    /// middle is left to read.
    @objc func tapped(_ tap: UITapGestureRecognizer) {
        guard let view = tap.view, view.bounds.width > 0 else { return }
        // Measured in the book, from its spine's side: mirrored, the book's left is the screen's right.
        let across = tap.location(in: view).x / view.bounds.width
        let count = across < 1 / 3 ? -1 : across > 2 / 3 ? 1 : 0
        if let page = geometry.firstPage(turning: count, from: bookmark.wrappedValue) {
            bookmark.wrappedValue = page
        }
    }

    private func leaf(_ index: Int) -> Leaf {
        if let leaf = made[index] { return leaf }
        let leaf = Leaf(index: index, page: page(index))
        made[index] = leaf
        return leaf
    }

    /// What is printed on leaf `index`: on facing pages the even ones are on the leading side of
    /// the spine, the odd ones on the trailing side. Where the leaf runs above the tab's space, its
    /// text is where it would be without.
    private func page(_ index: Int) -> LeafPage {
        LeafPage(
            page: RulesPage(rawValue: index),
            column: geometry.column(onLeaf: index % perScreen).offsetBy(dx: 0, dy: topBleed),
            pictureHeight: geometry.pictureHeight,
            typeSize: typeSize,
            isMirrored: isMirrored,
            visit: visits[index, default: 0])
    }

    // MARK: - UIPageViewControllerDataSource

    func pageViewController(_ book: UIPageViewController, viewControllerBefore leaf: UIViewController) -> UIViewController? {
        guard let index = (leaf as? Leaf)?.index, index > 0 else { return nil }
        return self.leaf(index - 1)
    }

    func pageViewController(_ book: UIPageViewController, viewControllerAfter leaf: UIViewController) -> UIViewController? {
        guard let index = (leaf as? Leaf)?.index, index + 1 < count else { return nil }
        return self.leaf(index + 1)
    }

    // MARK: - UIPageViewControllerDelegate

    func pageViewController(_ book: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        guard completed else { return }
        turnedAway(previousViewControllers)
        guard let first = (book.viewControllers?.first as? Leaf)?.index else { return }
        // A screen that still shows the bookmark keeps it, so that going from two pages to one and
        // back returns to the same page, not the one facing it.
        if geometry.screen(of: bookmark.wrappedValue) != geometry.screen(of: first) {
            bookmark.wrappedValue = first
        }
    }
}

/// A leaf of the book, which knows which it is.
private final class Leaf: UIHostingController<LeafPage> {
    let index: Int

    init(index: Int, page: LeafPage) {
        self.index = index
        super.init(rootView: page)
        // The book places its text clear of the screen's edges (`CurlReader.bleed`); a leaf that
        // curls over has no insets of its own.
        safeAreaRegions = []
    }

    required init?(coder: NSCoder) { nil }
}

/// One side of a leaf: a page of the rules, its text in `column`, on the menu's paper; or blank.
private struct LeafPage: View {
    let page: RulesPage?
    let column: CGRect
    /// The height of a piece's diagram (`BookGeometry.pictureHeight`).
    let pictureHeight: CGFloat?
    /// The tab's text size (`Leaves.typeSize`).
    let typeSize: DynamicTypeSize
    /// The book is drawn mirrored, and its print mirrored back.
    let isMirrored: Bool
    /// How many times the page has left the screen (`pageVisit`).
    let visit: Int

    var body: some View {
        ZStack(alignment: .topLeading) {
            MenuBackground()
            if let page {
                RulesPageView(page: page, isPaged: true)
                    .frame(width: column.width, height: column.height)
                    .padding(.leading, column.minX)
                    .padding(.top, column.minY)
            }
        }
        .scaleEffect(x: isMirrored ? -1 : 1, y: 1)
        // A leaf is hosted on its own, outside the tab's environment: its text is the tab's size,
        // its diagram the same size as the other pieces', and its board in the player's theme.
        .dynamicTypeSize(typeSize)
        .environment(\.bookPictureHeight, pictureHeight)
        .environment(\.pageVisit, visit)
        .themed()
    }
}
#endif
