import HexChessUI
import SwiftUI

/// The Learn tab: the rules of Gliński's game, read like a book in Apple's Books.
///
/// Where the space stands upright, a phone or an iPad held upright, the pages scroll in one column
/// (`ScrollReader`). Elsewhere they are turned a screen at a time, two facing pages, or on an
/// iPhone Duo open like a book one each side of the fold (`BookArrangement`, `CurlReader`,
/// `BookReader`). The top bar has only the table of contents: the book's title page names it, and
/// a tab's name there would cost the pages a line. The contents are where the Play tab has the
/// leaderboard's trophy, at the top left, and changing tabs turns the one into the other where they
/// stand (`TopCorner`); the system moves them with it, on an iPhone Duo into the column beside the
/// tab rail or beside the tab bar, at its left (`HomeTopBar`). On the Mac the contents are at the
/// left of the window's toolbar, and beside them, where the pages turn, the way back a page and on,
/// as Books and Safari have them (`LearnBook`); on an iPhone Duo, under the contents in the column
/// beside the tab rail.
struct LearnTab: View {
    /// The table of contents' icon.
    static let contentsSymbol = "list.bullet"

    /// A page the table of contents asks for, until the reader turns to it.
    @State private var request: RulesPage?

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            // The contents are in the window's toolbar, with the way back a page and on (`LearnBook`).
            HomeTopBar()
            #else
            HomeTopBar(leadingButtons: { LearnContents(request: $request) })
            #endif
            LearnBook(request: $request)
                .wideScreenTextBump()
        }
    }
}

/// The parts of the rules, and in part 2 each piece, to turn to: an icon at the top left on iPhone
/// and iPad, in the Play tab's trophy's place (beside the tab bar on an iPhone Duo held upright),
/// and on the Mac a button of the window's toolbar, as Books has its contents there.
private struct LearnContents: View {
    @Binding var request: RulesPage?

    var body: some View {
        Menu {
            entry(.introduction)
            Section("2. Piece Movement") {
                ForEach(RulesPage.pieces) { entry($0) }
            }
            entry(.differences)
            entry(.acknowledgements)
        } label: {
            #if os(macOS)
            Label("Contents", systemImage: LearnTab.contentsSymbol)
            #else
            TopCornerIcon(tab: .learn, systemName: LearnTab.contentsSymbol)
            #endif
        }
        .menuIndicator(.hidden)
        // From 1 at the top, as a book's contents read, also where the menu opens upward from
        // beside an iPhone Duo's tab bar: there the system would put 1 nearest the finger.
        .menuOrder(.fixed)
        #if os(macOS)
        .help("Contents")
        #else
        .crossPlatformHoverEffect()
        #endif
        .accessibilityLabel("Contents")
        .accessibilityIdentifier(A11y.Learn.contents)
    }

    private func entry(_ page: RulesPage) -> some View {
        Button(page.title) { request = page }
            .accessibilityIdentifier(A11y.Learn.entry(page.number))
    }
}

/// The book in the space under the top bar, arranged for it.
private struct LearnBook: View {
    @Binding var request: RulesPage?
    /// The first page on screen, kept as the book is made anew for one page or two.
    @State private var bookmark = 0

    /// The widest a page is drawn, a readable line, which grows with the text.
    @ScaledMetric(relativeTo: .body) private var readableWidth: CGFloat = 540
    /// How tall the longest of the pieces' pages is without its diagram, at a page's width: what
    /// sizes every piece's diagram (`BookGeometry.pictureHeight`).
    @State private var tallestPieceText: CGFloat = 0
    #if os(iOS)
    /// The system's bars run down the side of the screen, as on an iPhone Duo
    /// (`readsVerticalBar(_:)`): the way back and on are in the column beside the tab rail, and
    /// nothing lies across the top or the bottom of the screen.
    @State private var hasVerticalBar = false
    #endif

    var body: some View {
        GeometryReader { space in
            let geometry = bookGeometry(in: space)
            ZStack {
                // Nothing until the space has a size. The tab is first laid out with none, which is
                // not upright, and a book of pages to turn was made for it: on an iPhone its text
                // stood in a strip down the left edge, fading as the column came in. Made only once
                // there is a size, the reader comes up as it is, without a fade.
                if geometry.isLaidOut {
                    reader(for: geometry, bleed: bleed(in: space))
                        .background { measure(geometry) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            #if os(macOS)
            .toolbar { toolbar(geometry) }
            #else
            .toolbar { column(geometry) }
            #endif
        }
        #if os(iOS)
        .readsVerticalBar($hasVerticalBar)
        #endif
    }

    #if os(macOS)
    /// At the left of the window's toolbar, as in Books and Safari: the contents, and the way back
    /// a page and on (`TurnButtons`), which in a narrow window scroll to the page before or after.
    /// Always both: an item that comes and goes is put back at the toolbar's far end. The
    /// toolbar's own buttons, not the app's bare ones (`customLabelButtonStyle`).
    @ToolbarContentBuilder
    private func toolbar(_ geometry: BookGeometry) -> some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            LearnContents(request: $request)
                .buttonStyle(.automatic)
        }
        ToolbarItem(placement: .navigation) {
            turnButtons(geometry)
                .buttonStyle(.automatic)
        }
    }
    #else
    /// On an iPhone Duo, where the pages turn, the way back a page and on in the column beside the
    /// tab rail, under the table of contents (`HomeTopBar`), as the Mac has them beside its
    /// contents: a pair in a glass of its own, apart from the contents' (the system would draw the
    /// three in one), greyed out where there is nowhere to go. The foot of the pages keeps only its
    /// page numbers.
    @ToolbarContentBuilder
    private func column(_ geometry: BookGeometry) -> some ToolbarContent {
        if hasVerticalBar && geometry.isLaidOut && !geometry.scrolls {
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            TopBarItem(placement: .topBarTrailing, isInGlass: true) { turnButton(.back, geometry) }
            TopBarItem(placement: .topBarTrailing, isInGlass: true) { turnButton(.on, geometry) }
        }
    }

    private func turnButton(_ way: TurnButton.Way, _ geometry: BookGeometry) -> some View {
        TurnButton(way: way, geometry: geometry, bookmark: bookmark) { request = $0 }
    }
    #endif

    /// How far past the top and the bottom of the tab's space the paper runs. Where the system's
    /// bars run down the side, nothing lies across the top or the bottom of the screen, and a leaf
    /// curls over from the top of the screen to the bottom, its text where it was (`CurlReader`);
    /// elsewhere the book stays clear of the bars.
    private func bleed(in space: GeometryProxy) -> EdgeInsets {
        #if os(iOS)
        guard hasVerticalBar else { return EdgeInsets() }
        return EdgeInsets(top: space.safeAreaInsets.top, leading: 0, bottom: space.safeAreaInsets.bottom, trailing: 0)
        #else
        EdgeInsets()
        #endif
    }

    private func bookGeometry(in space: GeometryProxy) -> BookGeometry {
        var geometry = BookGeometry(
            arrangement: BookArrangement(size: space.size, fold: BookArrangement.fold(in: space)),
            size: space.size,
            readableWidth: readableWidth)
        geometry.pictureHeight = geometry.pictureHeight(belowText: tallestPieceText)
        return geometry
    }

    /// The pieces' pages without their diagrams, laid out unseen at a page's width, to find how much
    /// room the longest of them leaves for one: the diagrams are all drawn that size, so that they
    /// match from page to page.
    @ViewBuilder
    private func measure(_ geometry: BookGeometry) -> some View {
        if !geometry.scrolls {
            ZStack(alignment: .top) {
                ForEach(RulesPage.pieces) { page in
                    RulesPageText(page: page)
                        .frame(width: geometry.column(onLeaf: 0).width)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .hidden()
            .accessibilityHidden(true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tallestPieceText = $0 }
        }
    }

    #if os(iOS)
    /// How a page turns on an iPad and an iPhone Duo, of the ways Books offers there: curling over,
    /// like paper (`CurlReader`); or sliding off, Books' own default (`SlideReader`).
    private enum PageTurn {
        case curl, slide
    }

    private static let pageTurn = PageTurn.curl
    #endif

    /// Upright, the pages scroll. Otherwise, on an iPad and an iPhone Duo they turn as `pageTurn`
    /// says; on the Mac they slide, as Books slides them there (before macOS 15, which has no
    /// `ScrollPosition`, they scroll whatever the window's shape).
    private func reader(for geometry: BookGeometry, bleed: EdgeInsets) -> some View {
        ZStack {
            if geometry.scrolls {
                scroll
                    .transition(.opacity)
            } else {
                book(geometry, bleed: bleed)
                    .transition(.opacity)
            }
        }
        // Turning an iPad on its side, the column fades into the book and back.
        .animation(.smooth, value: geometry.scrolls)
    }

    private var scroll: some View {
        ScrollReader(readableWidth: readableWidth, bookmark: $bookmark, request: $request)
    }

    @ViewBuilder
    private func book(_ geometry: BookGeometry, bleed: EdgeInsets) -> some View {
        #if os(iOS)
        Group {
            switch Self.pageTurn {
            case .curl: CurlReader(geometry: geometry, bleed: bleed, bookmark: $bookmark, request: $request)
            case .slide: SlideReader(geometry: geometry, bookmark: $bookmark, request: $request)
            }
        }
        .environment(\.bookPictureHeight, geometry.pictureHeight)
        .overlay {
            // On an iPhone Duo they are in the column beside the tab rail (`column(_:)`).
            if !hasVerticalBar { turnButtons(geometry) }
        }
        #else
        // The way back and on are in the window's toolbar (`toolbar(_:)`).
        if #available(macOS 15, *) {
            BookReader(geometry: geometry, bookmark: $bookmark, request: $request)
                .environment(\.bookPictureHeight, geometry.pictureHeight)
        } else {
            scroll
        }
        #endif
    }

    private func turnButtons(_ geometry: BookGeometry) -> some View {
        TurnButtons(geometry: geometry, bookmark: bookmark) { request = $0 }
    }
}
