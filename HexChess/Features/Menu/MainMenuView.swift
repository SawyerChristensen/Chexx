import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The first screen: the logo, the title, and the main menu or one of its submenus, with the four
/// corner icons above.
struct MainMenuView: View {
    /// Which buttons show under the title.
    enum Page {
        case main, singlePlayer, passAndPlay, online
    }

    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @StateObject private var audioManager = AudioManager()
    // Built by AppComposition and handed down; this view owns none of them.
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var quickActionManager: QuickActionManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var page = Page.main
    @State private var hasSavedSinglePlayerGame = false
    @State private var hasSavedPassAndPlayGame = false

    var body: some View {
        // NavigationStack, not NavigationView. NavigationView's default style on native macOS is a
        // two-column split: the menu becomes a sidebar and the detail column sits empty beside it,
        // with a draggable divider. NavigationStack is single-column on every platform.
        NavigationStack {
            GeometryReader { geometry in
                ZStack {
                    VStack {
                        menuLogo(height: geometry.size.height)

                        PulsingTitleText(
                            fontSize: 40,
                            color: colorScheme == .dark ? Color.white : Color.black
                        )

                        Spacer()

                        buttons

                        Spacer()

                        if page != .main {
                            backButton
                        }

                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .onAppear { // whether the Resume buttons apply
                    hasSavedSinglePlayerGame = SavedGames.live.exists(.singlePlayer)
                    hasSavedPassAndPlayGame = SavedGames.live.exists(.passAndPlay)
                }

                MenuCornerButtons()

                Spacer() // pushes the icons to the top of the screen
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
            .background(Color(colorScheme == .dark ? Color.platformSystemGray6 : Color.white))
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch page {
        case .online:
            OnlineMenu(onPlay: audioManager.stopBackgroundMusic)
        case .singlePlayer:
            SinglePlayerMenu(hasSavedGame: hasSavedSinglePlayerGame, onPlay: audioManager.stopBackgroundMusic)
        case .passAndPlay:
            PassAndPlayMenu(hasSavedGame: hasSavedPassAndPlayGame, onPlay: audioManager.stopBackgroundMusic)
        case .main:
            MainMenuButtons(
                hasSavedPassAndPlayGame: hasSavedPassAndPlayGame,
                open: { page = $0 },
                onPlay: audioManager.stopBackgroundMusic)
        }
    }

    /// The "<" under a submenu, back to the main menu.
    private var backButton: some View {
        Button {
            withAnimation {
                page = .main
            }
        } label: {
            HStack {
                Image(systemName: "arrow.backward")
                    .font(.system(size: 43, weight: .semibold, design: .serif))
            }
        }
        .crossPlatformHoverEffect()
        .padding(.bottom, 17)
        .padding(.top, -17)
        .accessibilityIdentifier(A11y.Menu.back)
    }

    // Jumps to the submenu matching a Home Screen quick action tap, then clears it.
    private func handlePendingQuickAction() {
        guard let action = quickActionManager.pendingAction else { return }
        quickActionManager.pendingAction = nil
        withAnimation {
            switch action {
            case .vsCPU: page = .singlePlayer
            case .passAndPlay: page = .passAndPlay
            case .online: page = .online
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

    /// The king at the top of the menu, and the gap above it, in a menu `height` points tall.
    ///
    /// The gap depends on the height alone, never on which way round the window is (a Mac window can
    /// be any shape) or on which submenu is showing, so the logo stays put when one opens. It centres
    /// the main menu: as much space above the logo as below the last button. Under the title the
    /// leftover height is shared by three spacers, two of them below the buttons, so the space below
    /// is two thirds of `height - gap - mainMenuHeight`; making that equal to the gap gives
    /// `gap = 2 × (height - mainMenuHeight) / 5`. It stays between 31 points and 136, which a phone
    /// about 800 points tall reaches; from there, extra height goes to the spacers below.
    ///
    /// The logo is laid out before everything else, so in a window too short for a submenu it
    /// shrinks, rather than the buttons under it being squeezed.
    private func menuLogo(height: CGFloat) -> some View {
        Image("king_stencil")
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 136)
            .colorInvertIfDarkMode(colorScheme: colorScheme)
            .padding(.top, min(136, max(31, 2 * (height - Self.mainMenuHeight) / 5)))
            .layoutPriority(1)
    }

    /// The main menu's height with every spacer at its smallest, from the top of the logo to the
    /// bottom of its last button: the logo, the title, three buttons, and the space the stack puts
    /// between them. Measured on macOS; iOS draws these fixed-size fonts the same. Adding a button to
    /// the main menu means adding 87 here (a button and the space above it), or it sits off centre.
    private static let mainMenuHeight: CGFloat = 464
}

// Isolated in its own view so the repeatForever scale animation's implicit
// transaction only ever re-renders this Text, not all of MainMenuView's body.
private struct PulsingTitleText: View {
    let fontSize: CGFloat
    let color: Color

    @State private var scale: CGFloat = 0.98

    var body: some View {
        Text("Hex Chess")
            .font(.system(size: fontSize, weight: .semibold, design: .serif))
            .foregroundColor(color)
            .padding(.top, -5)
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

#Preview {
    MainMenuView()
}
