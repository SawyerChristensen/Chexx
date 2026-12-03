import HexChessUI
import SwiftUI

/// The Play tab: the logo and the main menu's buttons, or one of their submenus under a smaller
/// logo, with a back button in the top bar.
///
/// The logo, the buttons and the space below share the height evenly, so a short page and a tall
/// one both sit balanced. Where a page does not fit (a short Mac window) it scrolls rather than
/// squeezing. `MenuNavigationUITests.testTheTallestSubmenuFitsOnScreen` checks that the tallest
/// page, single player with a game to resume, fits without scrolling.
struct PlayTab: View {
    /// Which buttons show under the title.
    enum Page {
        case main, singlePlayer, passAndPlay, online
    }

    @Binding var page: Page
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void
    let openProfile: () -> Void

    @EnvironmentObject private var account: Account
    @Environment(\.colorScheme) private var colorScheme

    @State private var hasSavedSinglePlayerGame = false
    @State private var hasSavedPassAndPlayGame = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            // At least as tall as the space, so the spacers share what is left; taller, and it
            // scrolls. Not `ViewThatFits`, which would build the submenu twice, sheets and all.
            GeometryReader { space in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 12)
                        header
                        Spacer(minLength: 24)
                        buttons
                        Spacer(minLength: 24)
                    }
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { // whether the Resume buttons apply
            hasSavedSinglePlayerGame = SavedGames.live.exists(.singlePlayer)
            hasSavedPassAndPlayGame = SavedGames.live.exists(.passAndPlay)
        }
    }

    // MARK: - Top bar

    @ViewBuilder
    private var topBar: some View {
        if page == .main {
            HomeTopBar {
                Button(action: openProfile) {
                    HStack(spacing: 8) {
                        TopBarIcon(systemName: "person.crop.circle")
                        if account.isLoggedIn {
                            Text(verbatim: "\(account.elo)")
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                        }
                    }
                }
                .crossPlatformHoverEffect()
                .accessibilityLabel("Profile")
                .accessibilityIdentifier(A11y.Menu.profile)
            }
        } else {
            HomeTopBar {
                Button {
                    withAnimation(.snappy) { page = .main }
                } label: {
                    HStack(spacing: 4) {
                        TopBarIcon(systemName: "chevron.backward")
                        Text(pageTitle)
                            .font(.system(size: 20, weight: .medium, design: .serif))
                            .foregroundStyle(Color.primary)
                    }
                }
                .crossPlatformHoverEffect()
                .accessibilityLabel("Back")
                .accessibilityIdentifier(A11y.Menu.back)
            }
        }
    }

    private var pageTitle: LocalizedStringKey {
        switch page {
        case .main: ""
        case .singlePlayer: "Single Player"
        case .passAndPlay: "Pass & Play"
        case .online: "Online"
        }
    }

    // MARK: - Logo and buttons

    /// The king and the title: full size on the main menu, smaller under a submenu.
    private var header: some View {
        VStack(spacing: 4) {
            Image("king_stencil")
                .resizable()
                .scaledToFit()
                .frame(height: page == .main ? 136 : 72)
                .colorInvertIfDarkMode(colorScheme: colorScheme)
            PulsingTitleText(
                fontSize: page == .main ? 40 : 30,
                color: colorScheme == .dark ? .white : .black)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch page {
        case .online:
            OnlineMenu(onPlay: onPlay)
        case .singlePlayer:
            SinglePlayerMenu(hasSavedGame: hasSavedSinglePlayerGame, onPlay: onPlay)
        case .passAndPlay:
            PassAndPlayMenu(hasSavedGame: hasSavedPassAndPlayGame, onPlay: onPlay)
        case .main:
            MainMenuButtons(
                hasSavedPassAndPlayGame: hasSavedPassAndPlayGame,
                open: { next in withAnimation(.snappy) { page = next } },
                onPlay: onPlay)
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
