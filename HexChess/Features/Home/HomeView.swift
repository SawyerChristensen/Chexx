import HexChessFormats
import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The first screen: the system's tab view, a tab for each `HomeTab`. Its tab bar is along the
/// bottom on an iPhone and an iPhone Duo held upright, across the top on an iPad, down the side
/// of an iPhone Duo closed or open like a book, and in the window's toolbar on the Mac.
///
/// A game is shown in the Play tab in the menu's place, as the day's puzzle is in the Puzzles tab,
/// and the tab bar stays (`PlayTab`). This view keeps the game, as it keeps the puzzle, so that
/// another tab and back finds it still going.
struct HomeView: View {
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @StateObject private var audioManager = AudioManager()
    // Built by AppComposition and handed down; this view owns none of them.
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var quickActionManager: QuickActionManager
    @Environment(OnlineLobby.self) private var lobby
    @Environment(SharePlayLobby.self) private var sharePlay
    @Environment(\.gameServices) private var services

    @State private var tab = HomeTab.play
    /// What stands at the top left of each tab, which turns into the next tab's as the tabs change.
    @State private var corner = TopCorner()
    @State private var playPage = PlayTab.Page.main
    @State private var game: PlayingGame?
    @State private var puzzle: PuzzleSession?
    @Environment(LaunchHandoff.self) private var launch: LaunchHandoff?

    var body: some View {
        followingSharePlay(stacked)
            .environment(\.topCorner, corner)
            // The launch screen's king flies to the menu's logo only if the menu is on screen: a
            // launch into a game or another tab has none to fly to (`LaunchCurtain`).
            .onChange(of: tab == .play && game == nil, initial: true) { _, isMenu in
                launch?.menuIsShown = isMenu
            }
            // Over the tabs, the icon at the top left, which turns from one tab's into the next's.
            .overlay { TopCornerOverlay(corner: corner) }
            // A tab changed from here (a quick action, a notification) as well as by the tab bar.
            .onChange(of: tab) { corner.show(tab) }
            .onAppear {
                if launch?.isCovering != true { authenticateGameCenter() }
                if backgroundMusicEnabled {
                    audioManager.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
                }
                handlePendingQuickAction() // covers a cold launch from a Home Screen quick action
                takeInviteFromLaunch()
            }
            // Game Center signs in once the launch animation is over (December 2026: in a launch
            // trace on an iPhone 17 its welcome banner took the main thread for 90 ms just as the
            // king set off, and it came down over the animation). Its sheet, for a player not
            // signed in, comes over the menu, not under the board.
            .onChange(of: launch?.isCovering == true) { _, isCovering in
                if !isCovering { authenticateGameCenter() }
            }
            // Each time the app comes to the front: the week's puzzle reminders, planned again,
            // a game on a FaceTime call caught up, and the games won in Messages counted. The past
            // games go to and from iCloud then and as it is left.
            .modifier(WhenActive {
                services.historyCloud?.sync()
                sharePlay.appBecameActive()
                services.achievements.appBecameActive()
                Task { await PuzzleReminders.refresh() }
            } whenLeft: {
                services.historyCloud?.sync()
            })
            .onChange(of: backgroundMusicEnabled) {
                if backgroundMusicEnabled {
                    audioManager.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
                } else {
                    audioManager.stopBackgroundMusic()
                }
            }
            .onChange(of: quickActionManager.pendingAction) {
                handlePendingQuickAction() // covers a quick action tapped while already running
            }
            .onChange(of: quickActionManager.pendingGame, initial: true, openNotifiedGame)
            // A link to Hex Chess's part of the studio's site, tapped in Messages, Mail or a web page.
            .onChange(of: quickActionManager.pendingLink, initial: true, openLink)
            .onChange(of: quickActionManager.pendingInvite, initial: true, openInvite)
    }

    /// On the Mac the window's NavigationStack holds the whole tab view, as it did when a game was
    /// pushed over the tabs; the tabs' way back is laid out in its toolbar. NavigationStack, not
    /// NavigationView, whose default style on the Mac is a two-column split: the home screen as a
    /// sidebar, an empty column beside it.
    @ViewBuilder
    private var stacked: some View {
        #if os(macOS)
        NavigationStack { tabs }
        #else
        tabs
        #endif
    }

    /// The tab shown. As the player changes it, the top left is told first, before the tab is drawn,
    /// so that the icon there turns into the next tab's where it stands (`TopCorner`).
    private var selection: Binding<HomeTab> {
        Binding {
            tab
        } set: { newTab in
            corner.show(newTab)
            tab = newTab
        }
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18, macOS 15, *) {
            // Each tab written out, not in a `ForEach`: a `Tab` made in a `ForEach` loses its
            // accessibility identifier on the way to the tab bar's button, and the UI tests find
            // the tabs by it.
            TabView(selection: selection) {
                homeTab(.play)
                homeTab(.puzzles)
                homeTab(.learn)
                homeTab(.profile)
            }
            // Not `.sidebarAdaptable`: an iPad keeps the tab bar across its top, which the tabs'
            // top bars are laid out around (`HomeTopBar`).
            .tabViewStyle(.tabBarOnly)
        } else { // iOS 17 and macOS 14, which have no `Tab`
            TabView(selection: selection) {
                ForEach(HomeTab.allCases) { tab in
                    page(tab)
                        .tabItem { Label(tab.title, systemImage: tab.symbol) }
                        .tag(tab)
                }
            }
        }
    }

    @available(iOS 18, macOS 15, *)
    private func homeTab(_ tab: HomeTab) -> some TabContent<HomeTab> {
        Tab(value: tab) {
            page(tab)
        } label: {
            Label(tab.title, systemImage: tab.symbol)
        }
        .accessibilityIdentifier(tab.accessibilityIdentifier)
    }

    /// On iPhone and iPad each tab is the root of a `NavigationStack`, whose bar holds the tab's top
    /// bar (`HomeTopBar`).
    @ViewBuilder
    private func page(_ tab: HomeTab) -> some View {
        #if os(macOS)
        content(of: tab)
        #else
        NavigationStack { content(of: tab) }
        #endif
    }

    @ViewBuilder
    private func content(of tab: HomeTab) -> some View {
        switch tab {
        case .play:
            onBackground(playTab)
        case .puzzles:
            onBackground(PuzzlesTab(session: $puzzle))
        case .learn:
            onBackground(LearnTab())
        case .profile:
            onBackground(ProfileTab())
        }
    }

    private var playTab: some View {
        PlayTab(page: $playPage, game: $game, onPlay: audioManager.stopBackgroundMusic)
    }

    private func onBackground(_ page: some View) -> some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { MenuBackground().ignoresSafeArea() }
    }

    // MARK: - SharePlay

    /// The FaceTime call's game (`SharePlayLobby`) takes the Play tab, wherever the player is: its
    /// waiting page as it comes in, started here or by FaceTime's Join, and its board as soon as the
    /// other player is in it.
    private func followingSharePlay(_ content: some View) -> some View {
        content
            .onChange(of: sharePlay.match, initial: true, openSharePlayPage)
            .onChange(of: sharePlay.match?.isPaired, startSharePlayGame)
    }

    /// Another game on screen is left for it, as its Back would leave it.
    private func openSharePlayPage() {
        guard let match = sharePlay.match else { return }
        guard !match.isPaired else { return startSharePlayGame() }
        tab = .play
        game?.controller.stop()
        withAnimation {
            game = nil
            playPage = .sharePlay
        }
    }

    /// The board, whose way out is to the main menu, where SharePlay is.
    private func startSharePlayGame() {
        guard let match = sharePlay.take() else { return }
        let setup = GameSetup.nearby(match)
        let controller = setup.makeController(services: services)
        tab = .play
        game?.controller.stop()
        audioManager.stopBackgroundMusic()
        withAnimation {
            game = PlayingGame(setup: setup, controller: controller)
            playPage = .main
        }
        controller.start()
    }

    /// A game's notification tapped: the Online page opens the game (`OnlineMenu`), unless it is the
    /// game on screen already. Another game on screen is left for it, as its Back would leave it:
    /// saved, or kept by the server, it can be resumed.
    private func openNotifiedGame() {
        guard let code = quickActionManager.pendingGame else { return }
        tab = .play
        if let game, game.setup.match?.code == code {
            quickActionManager.pendingGame = nil
            return
        }
        game?.controller.stop()
        withAnimation {
            game = nil
            playPage = .online
        }
    }

    /// An invite link opened (`GameLink`): Join takes its code and joins the game (`JoinMenu`).
    /// Another game on screen is left for it, as for a notification's. The player's own game stays:
    /// on its board, or on Host's page that made it, which would delete it on leaving.
    private func openInvite() {
        guard let code = quickActionManager.pendingInvite else { return }
        tab = .play
        let isOwnGameOnHost = game == nil && playPage == .host && lobby.hostedCode == code
        if game?.setup.match?.code == code || isOwnGameOnHost {
            quickActionManager.pendingInvite = nil
            return
        }
        game?.controller.stop()
        withAnimation {
            game = nil
            playPage = .join
        }
    }

    /// `-invite <link>` at launch, standing in for a tap on the link (`LaunchArgument.invite`).
    private func takeInviteFromLaunch() {
        guard let link = AppEnvironment.value(of: .invite), let url = URL(string: link) else { return }
        open(url)
    }

    /// A link opened, which the window took (`QuickActionManager.pendingLink`).
    private func openLink() {
        guard let url = quickActionManager.pendingLink else { return }
        quickActionManager.pendingLink = nil
        open(url)
    }

    /// A link opened: a game's invite (`GameLink`), which Join takes, or a finished game's
    /// (`SharedGame`), which is shown. Any other is left alone.
    private func open(_ url: URL) {
        if let code = GameLink.code(from: url) {
            quickActionManager.pendingInvite = code
        } else if let shared = try? SharedGame(url: url) {
            show(shared)
        }
    }

    /// A finished game's link opened: the game is shown in the Play tab, to step through, in place
    /// of whatever page was there, which its way back returns to. The link is the game, so nothing
    /// is asked of the server but who its players are now (`GameReplay`). A game on screen is left
    /// for it, as for an invite's. A link that is no whole game does nothing.
    private func show(_ shared: SharedGame) {
        guard let replay = GameReplay(shared, profile: lobby.profile(of:)) else { return }
        let setup = GameSetup.replay(replay)
        // Nothing reacts to a game only looked at, so it reports to nothing.
        let controller = setup.makeController(services: .disconnected)
        tab = .play
        game?.controller.stop()
        audioManager.stopBackgroundMusic()
        withAnimation { game = PlayingGame(setup: setup, controller: controller) }
        controller.start()
    }

    // Jumps to the submenu matching a Home Screen quick action tap, or to the Puzzles tab for a
    // daily puzzle reminder's, then clears it.
    private func handlePendingQuickAction() {
        guard let action = quickActionManager.pendingAction else { return }
        quickActionManager.pendingAction = nil
        let page: PlayTab.Page
        switch action {
        case .dailyPuzzle:
            tab = .puzzles
            return
        case .vsCPU: page = .singlePlayer
        case .passAndPlay: page = .passAndPlay
        case .online: page = .online
        }
        tab = .play
        withAnimation { playPage = page }
    }

    private func authenticateGameCenter() {
        #if canImport(UIKit)
        if let root = UIApplication.shared.activeRootViewController {
            gameCenter.authenticateLocalPlayer(presentingViewController: root)
        }
        #elseif os(macOS)
        if let root = NSApplication.shared.activeWindow?.contentViewController {
            gameCenter.authenticateLocalPlayer(presentingViewController: root)
        }
        #endif
    }
}

/// What is done each time the app comes to the front, and as it is left. A view of its own, which
/// reads the scene's phase: read in `HomeView`, each change of phase had it make the whole tab view
/// again.
private struct WhenActive: ViewModifier {
    let action: () -> Void
    let whenLeft: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase, initial: true) {
            switch scenePhase {
            case .active: action()
            case .inactive: break // on the way in or out
            case .background: whenLeft()
            @unknown default: break
            }
        }
    }
}

#Preview {
    HomeView()
}
