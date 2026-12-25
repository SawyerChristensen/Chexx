import HexChessUI
import SwiftUI

/// The Play tab: the logo and the main menu's buttons, or one of their submenus. At the top left
/// the main menu's trophy, which on a submenu turns into the way back, one page back
/// (`MenuCornerButton`). Every page keeps the main menu's shape, a big filled button over a pair.
/// On an iPhone Duo, where the system moves the top bar's buttons, the chevron goes to the main
/// menu and a submenu has a Back of its own too, in the pair (`MenuBackButton`). The logo
/// is full size on every page but single player, whose three pickers leave no room for it: there it
/// is smaller, unless it is beside them or has half a folded screen to itself. A page is its options
/// (pickers, which the main menu and the online pages have none of) over its buttons. Under the
/// king the title names the page, and turns into the next page's name with it (`MenuTitle`); on
/// Host's page, once it has made a game, the title is the game's code.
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
///
/// A game is shown here too, in the menu's place, as the Puzzles tab shows its board: under the
/// same top bar, whose corner button turns into the way out of the game where it stands, the
/// settings untouched beside it, and over the same tab bar, which stays. The home screen keeps the
/// game (`PlayingGame`), so another tab and back finds it still going; leaving it, by the corner
/// button, stops it and shows the page it was started from.
struct PlayTab: View {
    /// Which buttons show under the title.
    enum Page: CaseIterable {
        case main, singlePlayer, passAndPlay, online
        /// Under Online: a game for a friend, by its code or in iMessage (`HostMenu`).
        case host
        /// Under Online: a friend's game, by its code, or someone's nearby (`JoinMenu`).
        case join
        /// The FaceTime call's game, until the other player is in it (`SharePlayMenu`).
        case sharePlay
    }

    @Binding var page: Page
    /// The game on screen in the menu's place, if one is.
    @Binding var game: PlayingGame?
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby
    @Environment(SharePlayLobby.self) private var sharePlay
    @Environment(\.gameServices) private var services
    @AppStorage(SettingsKey.hasEnteredOnlineGame.name) private var hasEnteredOnlineGame = false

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
    /// The page coming in is further from the main menu than the one it replaces (`MenuTitle`).
    @State private var goesDeeper = true
    /// The whole screen, bars and all, in global coordinates: what the group is centred in. On the
    /// Mac the whole window, its title bar and toolbar with the tabs included (`readsScreen`).
    @State private var screen = CGRect.zero
    @State private var isShowingLeaderboard = false
    /// The system has the top bar's chevron somewhere other than the top left (`HomeTopBar`).
    @State private var isCornerMoved = false
    /// The way back was pressed while a page turned: it goes back once the turn is done.
    @State private var isBackPending = false
    @State private var joinStage = JoinMenu.Stage.choosing
    /// The code of the game Host's page made, which the title shows in Host's place (`HostMenu`).
    @State private var hostCode: String?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            // One over the other while the game fades in over the menu, or out of it.
            ZStack {
                if let game {
                    GameScreen(game: game, leave: leaveGame)
                        // Another game is a screen of its own, its result not yet shown.
                        .id(ObjectIdentifier(game.controller))
                        .transition(.opacity)
                } else {
                    menu
                        .transition(.opacity)
                }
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
        // The next page is on screen under this one: now the turn. Once, though the task starts
        // again as the tab comes back on screen: a second turn ended the first at once, and the
        // first's own end then came in the middle of whatever turn followed.
        .task(id: leavingPage) {
            guard leavingPage != nil, !isTurned else { return }
            withAnimation(Self.turn) {
                isTurned = true
            } completion: {
                leavingPage = nil
                isTurned = false
                if isBackPending {
                    isBackPending = false
                    if page != .main { cornerBack() }
                }
            }
        }
        .onAppear(perform: lookForSavedGames)
        // SharePlay's page left, by Back or for anything else: the call's game is left with it. One
        // that started has been taken by the board already (`HomeView`).
        .onChange(of: page) { before, _ in
            if before == .sharePlay { sharePlay.cancel() }
        }
        // A game began: Join is put back to Enter Code and Bluetooth for when the menu returns.
        // A game went, here or by the home screen: whether there is one to resume now.
        .onChange(of: game == nil) {
            if game != nil { joinStage = .choosing } else { lookForSavedGames() }
        }
    }

    /// The menu: at least as tall as the space, with the group placed in it; taller, and it
    /// scrolls. Not `ViewThatFits`, which would build the submenu twice, sheets and all.
    private var menu: some View {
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
                    .environment(\.menuHasPageBack, isCornerMoved)
                    // Folding, unfolding and turning: from one arrangement to the next.
                    .animation(.smooth, value: arrangement)
            }
            .scrollBounceBehavior(.basedOnSize)
            .softTopEdge()
        }
    }

    /// Whether the Resume buttons apply.
    private func lookForSavedGames() {
        hasSavedSinglePlayerGame = SavedGames.live.exists(.singlePlayer)
        hasSavedPassAndPlayGame = SavedGames.live.exists(.passAndPlay)
    }

    /// A distance between two frames: none where either is not yet laid out, and so at infinity.
    private static func length(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(value, 0) : 0
    }

    // MARK: - A game

    /// Shows the game `setup` begins in the menu's place, and begins it. The game is read, made or
    /// joined only now, not as the menu is drawn, so that opening a page never reads or deletes a
    /// saved game.
    private func play(_ setup: GameSetup) {
        guard game == nil else { return }
        if setup.match != nil { hasEnteredOnlineGame = true }
        let controller = setup.makeController(services: services)
        onPlay()
        withAnimation(Self.turn) { game = PlayingGame(setup: setup, controller: controller) }
        controller.start()
    }

    /// Stops the game and shows the page it was started from again, with Resume if the game was
    /// saved.
    private func leaveGame() {
        game?.controller.stop()
        lookForSavedGames()
        withAnimation(Self.turn) { game = nil }
    }

    // MARK: - Top bar

    /// On the main menu the way to the leaderboard, and the player's rating in the bar's middle
    /// (`MenuRating`, on the Online pages too), a tap on which opens it as well; on a submenu, in the trophy's place, the way back, a
    /// chevron alone, which an iPhone Duo moves to the side with the settings (`HomeTopBar`). One
    /// top bar for every page, so that its buttons change rather than go. No title: the page says
    /// what it is, and a title beside the way back named where it leaves, not where it goes. On the
    /// Mac a submenu's way back is in the window's toolbar, and the main menu has nothing there: its
    /// Leaderboard is a button of its own (`showLeaderboard`). In a game the same bar, its button the
    /// way out of the game and no rating, so that nothing in it moves as the game comes and goes.
    @ViewBuilder
    private var topBar: some View {
        #if os(macOS)
        if game != nil || laidOutPage != .main {
            HomeTopBar(leadingButtons: { cornerButton })
        }
        #else
        HomeTopBar(
            leadingButtonsMoved: $isCornerMoved, leadingButtons: { cornerButton },
            middle: {
                MenuRating(isShown: game == nil && MenuRating.isShown(on: laidOutPage)) {
                    // Not while a page turns, as the trophy does not.
                    if leavingPage == nil { isShowingLeaderboard = true }
                }
            })
        #endif
    }

    private var cornerButton: some View {
        MenuCornerButton(
            isBack: laidOutPage != .main, isOnlyBack: !isCornerMoved, leavesGame: game != nil, action: pressCorner)
    }

    /// The top-left button: out of a game, to the leaderboard from the main menu, back from a
    /// submenu. While a page turns, the way back is kept for when the turn is done, so that leaving
    /// a page as it opens is not lost; the trophy, or a second press of the way back as the main
    /// menu turns in, does nothing rather than open the leaderboard. As the icon does, it goes by
    /// the page the turn is under way to (`laidOutPage`).
    private func pressCorner() {
        if game != nil {
            leaveGame()
        } else if leavingPage != nil {
            if laidOutPage != .main { isBackPending = true }
        } else if page == .main {
            isShowingLeaderboard = true
        } else {
            cornerBack()
        }
    }

    /// The way back at the top left: one page back, or where the system has moved it (an iPhone
    /// Duo), and the page has a Back of its own, to the main menu.
    private func cornerBack() {
        if isCornerMoved { go(to: .main) } else { goBack() }
    }

    /// One page back: from Host and Join to Online, from the rest to the main menu. Join first puts
    /// away a code being typed, or stops looking nearby.
    private func goBack() {
        switch page {
        case .join where joinStage != .choosing:
            withAnimation(.snappy) { joinStage = .choosing }
        case .host, .join:
            go(to: .online)
        case .main, .singlePlayer, .passAndPlay, .online, .sharePlay:
            go(to: .main)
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
        if next == .join { joinStage = .choosing }
        counterparts = slots(on: page).intersection(slots(on: next))
        goesDeeper = next.depth > page.depth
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
        // Pass & Play and Host at the left of the pair, and elsewhere only a page's own Back.
        let hasLeading = page == .main || page == .online || isCornerMoved
        let hasTrailing = switch page {
        case .main, .online, .join: true
        case .singlePlayer: hasSavedSinglePlayerGame
        case .passAndPlay: hasSavedPassAndPlayGame
        case .host: MessagesInvite.isAvailable
        case .sharePlay: false
        }
        return Set([.featured] + (hasLeading ? [.leading] : []) + (hasTrailing ? [.trailing] : []))
    }

    /// The logo over the page, beside it, or either side of a fold. One layout that changes its
    /// arrangement, so turning an iPad or folding an iPhone Duo keeps the buttons, and any sheet
    /// they show, as they are.
    private func logoAndButtons(
        _ arrangement: MenuArrangement, in size: CGSize, beyond: (above: CGFloat, below: CGFloat)
    ) -> some View {
        let shown = laidOutPage
        return LogoAndButtons(
            arrangement: arrangement, size: size, beyond: beyond, logoIsFull: shown.logoIsFull(in: arrangement)
        ) {
            MenuHeader(
                pages: shownPages, shown: shown, code: hostCode, arrangement: arrangement, goesDeeper: goesDeeper)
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
        case .main, .online, .host, .join, .sharePlay:
            EmptyView()
        }
    }

    @ViewBuilder
    private func buttons(for page: Page) -> some View {
        switch page {
        case .online:
            OnlineMenu(open: go(to:), play: play)
        case .host:
            HostMenu(code: $hostCode, back: goBack, play: play)
        case .join:
            JoinMenu(stage: $joinStage, back: goBack, play: play)
        case .sharePlay:
            SharePlayMenu(back: goBack)
        case .singlePlayer:
            SinglePlayerMenu(
                hasSavedGame: hasSavedSinglePlayerGame, back: { go(to: .main) }, play: play)
        case .passAndPlay:
            PassAndPlayMenu(
                hasSavedGame: hasSavedPassAndPlayGame, back: { go(to: .main) }, play: play)
        case .main:
            MainMenuButtons(
                hasSavedPassAndPlayGame: hasSavedPassAndPlayGame,
                open: go(to:),
                play: play,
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
