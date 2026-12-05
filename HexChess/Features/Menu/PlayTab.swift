import HexChessUI
import SwiftUI

/// The Play tab: the logo and the main menu's buttons, or one of their submenus. At the top left
/// the main menu's trophy, which on a submenu turns into the way back to it (`MenuCornerButton`).
/// Every page keeps the main menu's shape, a big filled button over a pair, and a submenu's own
/// Back, one page back, stands in the pair, where a thumb reaches it (`MenuBackButton`). The logo
/// is full size on the main menu and on the Online, Host and Join pages, whose buttons take the
/// main menu's places; smaller over the longer single-player and Pass & Play pages, and full size
/// again wherever it is beside them or has half a folded screen to itself. A page is its options
/// (pickers, which the main menu and the online pages have none of) over its buttons.
///
/// The logo and the buttons are one group, a fixed gap apart: the logo over the buttons where the
/// space is upright (an iPhone, an iPad held upright), beside them where it is wide (an iPad on its
/// side, most Mac windows). The spare space goes around the group, never between the title and the
/// buttons. The group is in the middle of the screen's height, not of the space under the top bar:
/// the bars are kept clear of, but do not push it down (`MenuLayout`). Where a page does not fit
/// (a short Mac window) it scrolls rather than squeezing. Where there is room
/// (an iPad, a large Mac window) the whole group is drawn larger, by `MenuScale`. Going from page
/// to page, the buttons turn into their counterparts on the next page (`MenuMorph`): the next page
/// is put under this one, then both turn together, and this one is dropped once the turn is done.
/// `MenuNavigationUITests.testTheTallestSubmenuFitsOnScreen` checks that the tallest page, single
/// player with a game to resume, fits without scrolling.
///
/// On a partly folded iPhone Duo the group parts at the fold. Held like a book, the logo is in the
/// middle of the left half and the page in the middle of the right. Held like a laptop, the logo
/// and the page's options are side by side in the top half, and its buttons alone in the bottom
/// half (`MenuArrangement`, `MenuLayout`). Folding and unfolding, they glide between the two.
struct PlayTab: View {
    /// Which buttons show under the title.
    enum Page {
        case main, singlePlayer, passAndPlay, online
        /// Under Online: a game for a friend, by its code or in iMessage (`HostMenu`).
        case host
        /// Under Online: a friend's game, by its code, or someone's nearby (`JoinMenu`).
        case join
    }

    @Binding var page: Page
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby

    @State private var hasSavedSinglePlayerGame = false
    @State private var hasSavedPassAndPlayGame = false
    /// Where a page's buttons find the ones they turn into (`MenuMorph`).
    @Namespace private var morphs
    /// While `page` comes in: the page it replaces, on screen over it until the turn is done.
    @State private var leavingPage: Page?
    /// The turn is under way: the buttons are on their way from the leaving page's places to the
    /// new page's. Until then the new page lies under the old, its buttons in the old ones' places.
    @State private var isTurned = false
    /// The places whose buttons have counterparts on both pages (`MenuMorph`).
    @State private var counterparts: Set<MenuSlot> = []
    /// The whole screen, bars and all, in global coordinates: what the group is centred in. On the
    /// Mac the whole window, its title bar and toolbar with the tabs included (`readsScreen`).
    @State private var screen = CGRect.zero
    @State private var isShowingLeaderboard = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            // At least as tall as the space, with the group placed in it; taller, and it scrolls.
            // Not `ViewThatFits`, which would build the submenu twice, sheets and all.
            GeometryReader { space in
                let arrangement = MenuArrangement(size: space.size, fold: MenuFold.band(in: space))
                let frame = space.frame(in: .global)
                // How far the screen goes on past the space: the bars above it and below it.
                let beyond = (
                    above: Self.length(frame.minY - screen.minY),
                    below: Self.length(screen.maxY - frame.maxY))
                ScrollView {
                    // The layout fills the space from its corner, so a fold it was given lines up
                    // with the screen's.
                    logoAndButtons(arrangement, in: space.size, beyond: beyond)
                        // A press landing on a button on its way across would press it.
                        .allowsHitTesting(leavingPage == nil)
                        .environment(\.menuScale, arrangement.scale(for: space.size))
                        .environment(\.menuMorphs, morphs)
                        // Folding, unfolding and turning: from one arrangement to the next.
                        .animation(.smooth, value: arrangement)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .readsScreen($screen)
        // Here, not on the button: the system builds a toolbar's buttons anew as it moves them
        // between the top and the side of an iPhone Duo, which would close the leaderboard.
        .crossPlatformFullScreenCover(isPresented: $isShowingLeaderboard) {
            // Handed on explicitly: a full-screen cover is its own presentation.
            LeaderboardView()
                .environment(lobby)
        }
        // The next page is on screen under this one: now the turn.
        .task(id: leavingPage) {
            guard leavingPage != nil else { return }
            withAnimation(Self.turn) {
                isTurned = true
            } completion: {
                leavingPage = nil
                isTurned = false
            }
        }
        .onAppear { // whether the Resume buttons apply
            hasSavedSinglePlayerGame = SavedGames.live.exists(.singlePlayer)
            hasSavedPassAndPlayGame = SavedGames.live.exists(.passAndPlay)
        }
    }

    /// A distance between two frames: none where either is not yet laid out, and so at infinity.
    private static func length(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(value, 0) : 0
    }

    // MARK: - Top bar

    /// On the main menu the way to the leaderboard; on a submenu, in its place, the way back, a
    /// chevron alone, which an iPhone Duo moves to the side with the settings (`HomeTopBar`). One
    /// top bar for every page, so that its buttons change rather than go. No title: the page says
    /// what it is, and a title beside the way back named where it leaves, not where it goes. On the
    /// Mac a submenu's way back is in the window's toolbar, and the main menu has nothing there: its
    /// Leaderboard is a button of its own (`showLeaderboard`).
    @ViewBuilder
    private var topBar: some View {
        #if os(macOS)
        if laidOutPage != .main {
            HomeTopBar(leadingButtons: { cornerButton })
        }
        #else
        HomeTopBar(leadingButtons: { cornerButton })
        #endif
    }

    private var cornerButton: some View {
        MenuCornerButton(isBack: laidOutPage != .main) {
            if page == .main {
                isShowingLeaderboard = true
            } else {
                go(to: .main)
            }
        }
    }

    /// On the Mac, the main menu's Leaderboard button opens the leaderboard (`MainMenuButtons`);
    /// elsewhere the trophy at the top left does.
    private var showLeaderboard: (() -> Void)? {
        #if os(macOS)
        { isShowingLeaderboard = true }
        #else
        nil
        #endif
    }

    // MARK: - Logo and buttons

    /// Opens `next`: its buttons glide from where this page's stand to their own, as one with them,
    /// the old words blurring out as the new blur in (`MenuMorph`). First the next page is put under
    /// this one, its buttons on these; the turn itself waits for that to be on screen.
    private func go(to next: Page) {
        guard next != page, leavingPage == nil else { return }
        counterparts = slots(on: page).intersection(slots(on: next))
        leavingPage = page
        page = next
    }

    /// The page the layout is sized to: the one leaving, until the turn gets under way.
    private var laidOutPage: Page {
        if let leavingPage, !isTurned { leavingPage } else { page }
    }

    /// On screen: the page, and while it comes in, the one it replaces, over it.
    private var shownPages: [Page] {
        [page] + (leavingPage.map { [$0] } ?? [])
    }

    /// How long a page takes to turn into the next.
    private static let turn = Animation.snappy(duration: 0.3)

    /// The places `page` has a button in (`morphs(as:)`).
    private func slots(on page: Page) -> Set<MenuSlot> {
        let pair: Set<MenuSlot> = [.featured, .leading]
        switch page {
        case .main, .online, .join: return [.featured, .leading, .trailing]
        case .singlePlayer: return hasSavedSinglePlayerGame ? pair.union([.trailing]) : pair
        case .passAndPlay: return hasSavedPassAndPlayGame ? pair.union([.trailing]) : pair
        case .host: return MessagesInvite.isAvailable ? pair.union([.trailing]) : pair
        }
    }

    /// The logo over the page, beside it, or either side of a fold. One layout that changes its
    /// arrangement, so turning an iPad or folding an iPhone Duo keeps the buttons, and any sheet
    /// they show, as they are.
    private func logoAndButtons(
        _ arrangement: MenuArrangement, in size: CGSize, beyond: (above: CGFloat, below: CGFloat)
    ) -> some View {
        // Over a long page the logo makes room for it; beside it, or in a half of its own, it need not.
        let shown = laidOutPage
        let isFull = shown == .main || shown == .online || shown == .host || shown == .join || arrangement != .stacked
        return LogoAndButtons(arrangement: arrangement, size: size, beyond: beyond, logoIsFull: isFull) {
            MenuHeader(isFull: isFull)
        } options: {
            ForEach(shownPages, id: \.self) { page in
                asPage(page, options(for: page))
            }
        } buttons: {
            ForEach(shownPages, id: \.self) { page in
                asPage(page, buttons(for: page))
            }
        }
    }

    @ViewBuilder
    private func options(for page: Page) -> some View {
        switch page {
        case .singlePlayer:
            SinglePlayerOptions()
        case .passAndPlay:
            VariantPicker().fadesAsPageLeaves()
        case .main, .online, .host, .join:
            EmptyView()
        }
    }

    @ViewBuilder
    private func buttons(for page: Page) -> some View {
        switch page {
        case .online:
            OnlineMenu(open: go(to:), onPlay: onPlay)
        case .host:
            HostMenu(back: { go(to: .online) }, onPlay: onPlay)
        case .join:
            JoinMenu(back: { go(to: .online) }, onPlay: onPlay)
        case .singlePlayer:
            SinglePlayerMenu(
                hasSavedGame: hasSavedSinglePlayerGame, back: { go(to: .main) }, onPlay: onPlay)
        case .passAndPlay:
            PassAndPlayMenu(
                hasSavedGame: hasSavedPassAndPlayGame, back: { go(to: .main) }, onPlay: onPlay)
        case .main:
            MainMenuButtons(
                hasSavedPassAndPlayGame: hasSavedPassAndPlayGame,
                open: go(to:),
                onPlay: onPlay,
                showLeaderboard: showLeaderboard)
        }
    }

    /// `content`, of `page`, as it comes in or goes (`MenuMorph`), and sizing the layout or not.
    private func asPage(_ page: Page, _ content: some View) -> some View {
        let isComing = page == self.page && leavingPage != nil && !isTurned
        let isGoing = page == leavingPage && isTurned
        return content
            .environment(\.menuArriving, isComing ? counterparts : nil)
            .environment(\.menuLeaving, isGoing ? counterparts : nil)
            .layoutValue(key: SizesMenuPage.self, value: page == laidOutPage)
    }
}

/// The logo, the page's options and its buttons in one layout (`MenuLayout`), a gap apart that
/// grows with `menuScale`, or either side of a fold.
private struct LogoAndButtons<Header: View, Options: View, Buttons: View>: View {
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
            header
            // Each a stack of its own, where the page going out lies over the one coming in
            // (`MenuMorph`), and an empty one where the page has no options.
            MenuPageStack { options }
                .frame(maxWidth: MenuButtonLabel.width * scale)
            MenuPageStack { buttons }
                .frame(maxWidth: MenuButtonLabel.width * scale)
                .buttonStyle(MenuButtonPressStyle())
        }
    }
}

/// The king and the title: full size on the main menu and the online pages, smaller over the
/// longer pages.
private struct MenuHeader: View {
    let isFull: Bool

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: (isFull ? 10 : 4) * scale) {
            Image("king_stencil")
                .resizable()
                .scaledToFit()
                .frame(height: (isFull ? 136 : 72) * scale)
                .colorInvertIfDarkMode(colorScheme: colorScheme)
            PulsingTitleText(
                fontSize: (isFull ? 40 : 30) * scale,
                color: colorScheme == .dark ? .white : .black)
        }
    }
}

// Isolated in its own view so the repeatForever scale animation's implicit
// transaction only ever re-renders this Text, not all of PlayTab's body.
private struct PulsingTitleText: View {
    let fontSize: CGFloat
    let color: Color

    @State private var scale: CGFloat = 0.98

    var body: some View {
        Text("Hex Chess")
            .font(.system(size: fontSize, weight: .semibold, design: .serif))
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .scaleEffect(scale)
            .accessibilityIdentifier(A11y.Menu.title)
            .onAppear {
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    scale = 1.02
                }
            }
    }
}

/// The pages on screen, one over the other, centred, the size of the one marked to size it
/// (`SizesMenuPage`): while a page turns into the next, the layout moves from the old page's size
/// to the new one's with the turn, not when the old page goes.
private struct MenuPageStack: Layout {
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

private nonisolated struct SizesMenuPage: LayoutValueKey {
    static let defaultValue = true
}
