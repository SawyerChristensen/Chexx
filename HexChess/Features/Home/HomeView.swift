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
/// A game covers the tabs, so that it is never left running behind another tab (a game stops when
/// it disappears). On iPhone and iPad a game is pushed onto the Play tab's own `NavigationStack`
/// and hides the tab bar (`GameScreen`). On the Mac no view can hide the tabs, so there the stack
/// holds the whole tab view and a game is pushed over all of it.
struct HomeView: View {
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @StateObject private var audioManager = AudioManager()
    // Built by AppComposition and handed down; this view owns none of them.
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var quickActionManager: QuickActionManager

    @State private var tab = HomeTab.play
    @State private var playPage = PlayTab.Page.main
    @State private var puzzle: PuzzleSession?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        stacked
            .onAppear {
                authenticateGameCenter()
                if backgroundMusicEnabled {
                    audioManager.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
                }
                handlePendingQuickAction() // covers a cold launch from a Home Screen quick action
            }
            .onChange(of: scenePhase, initial: true) {
                // Each time the app comes to the front: the week's puzzle reminders, planned again.
                if scenePhase == .active { Task { await PuzzleReminders.refresh() } }
            }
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
            .onChange(of: quickActionManager.pendingGame, initial: true) {
                // A turn notification tapped: the Online page opens its game.
                guard quickActionManager.pendingGame != nil else { return }
                tab = .play
                withAnimation { playPage = .online }
            }
    }

    /// NavigationStack, not NavigationView, whose default style on the Mac is a two-column split:
    /// the home screen as a sidebar, an empty column beside it.
    @ViewBuilder
    private var stacked: some View {
        #if os(macOS)
        NavigationStack { tabs }
        #else
        tabs
        #endif
    }

    @ViewBuilder
    private var tabs: some View {
        if #available(iOS 18, macOS 15, *) {
            // Each tab written out, not in a `ForEach`: a `Tab` made in a `ForEach` loses its
            // accessibility identifier on the way to the tab bar's button, and the UI tests find
            // the tabs by it.
            TabView(selection: $tab) {
                homeTab(.play)
                homeTab(.puzzles)
                homeTab(.learn)
                homeTab(.profile)
            }
            // Not `.sidebarAdaptable`: its sidebar button stays on an iPad while a game hides the
            // tabs, and the sidebar would let the player leave the game running behind another tab.
            .tabViewStyle(.tabBarOnly)
        } else { // iOS 17 and macOS 14, which have no `Tab`
            TabView(selection: $tab) {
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
    /// bar (`HomeTopBar`); the Play tab's also takes a game.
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
        PlayTab(page: $playPage, onPlay: audioManager.stopBackgroundMusic)
    }

    private func onBackground(_ page: some View) -> some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { MenuBackground().ignoresSafeArea() }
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

#Preview {
    HomeView()
}
