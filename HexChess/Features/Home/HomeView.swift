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
                    Text("Learn")
                        .font(.system(size: 26, weight: .semibold, design: .serif))
                        .foregroundStyle(Color.primary)
                }
                TutorialSheet(showsCloseButton: false)
                    .frame(maxWidth: 700)
            }
        case .profile:
            ProfileTab()
        }
    }

    // Jumps to the submenu matching a Home Screen quick action tap, then clears it.
    private func handlePendingQuickAction() {
        guard let action = quickActionManager.pendingAction else { return }
        quickActionManager.pendingAction = nil
        tab = .play
        withAnimation {
            switch action {
            case .vsCPU: playPage = .singlePlayer
            case .passAndPlay: playPage = .passAndPlay
            case .online: playPage = .online
            }
        }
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
