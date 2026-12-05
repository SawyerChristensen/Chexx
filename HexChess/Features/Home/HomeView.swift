import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The first screen: one tab at a time (play, puzzles, learn, profile), with the tab bar along the bottom.
/// A game is pushed onto the `NavigationStack` that holds all of it, so it covers the tab bar too.
struct HomeView: View {
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @StateObject private var audioManager = AudioManager()
    // Built by AppComposition and handed down; this view owns none of them.
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var quickActionManager: QuickActionManager

    @State private var tab = HomeTab.play
    @State private var playPage = PlayTab.Page.main
    @State private var puzzle: PuzzleSession?
    /// While signing in on the profile tab, the keyboard takes the tab bar's place.
    @State private var isKeyboardVisible = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // NavigationStack, not NavigationView. NavigationView's default style on native macOS is a
        // two-column split: the home screen becomes a sidebar and the detail column sits empty
        // beside it, with a draggable divider. NavigationStack is single-column on every platform.
        NavigationStack {
            VStack(spacing: 0) {
                selectedTab
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !isKeyboardVisible {
                    HomeTabBar(selection: $tab)
                }
            }
            .background { MenuBackground().ignoresSafeArea() }
            .tracksKeyboard($isKeyboardVisible)
            #if canImport(UIKit)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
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
    }

    @ViewBuilder
    private var selectedTab: some View {
        switch tab {
        case .play:
            PlayTab(page: $playPage, onPlay: audioManager.stopBackgroundMusic) { tab = .profile }
        case .puzzles:
            PuzzlesTab(session: $puzzle)
        case .learn:
            VStack(spacing: 0) {
                HomeTopBar {
                    TopBarTitle("Learn")
                }
                TutorialSheet(showsCloseButton: false)
                    .frame(maxWidth: 700)
                    .wideScreenTextBump()
            }
        case .profile:
            ProfileTab()
        }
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
