import HexChessUI
import SwiftUI

/// The Play tab: the logo and the main menu's buttons, or one of their submenus under a smaller
/// logo, with a back button in the top bar.
///
/// The logo and the buttons are one group, a fixed gap apart: the logo over the buttons where the
/// space is upright (an iPhone, an iPad held upright), beside them where it is wide (an iPad on its
/// side, most Mac windows). The spare space goes around the group, never between the title and the
/// buttons. Side by side, the group is in the middle of the space; stacked, it sits above the
/// middle (`VerticalAlignment.menuGroup`), since a tall group in the true middle looks low. Where a
/// page does not fit (a short Mac window) it scrolls rather than squeezing. Where there is room
/// (an iPad, a large Mac window) the whole group is drawn larger, by `MenuScale`. Going from page
/// to page, the button pressed turns into the next page's main button (`MenuMorph`).
/// `MenuNavigationUITests.testTheTallestSubmenuFitsOnScreen` checks that the tallest page, single
/// player with a game to resume, fits without scrolling.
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

    @State private var hasSavedSinglePlayerGame = false
    @State private var hasSavedPassAndPlayGame = false
    /// Where a page's buttons find the ones they turn into (`MenuMorph`).
    @Namespace private var morphs
    /// While the page fades out ahead of the next, the page whose button stays (`MenuMorph`).
    @State private var leaving: Page?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            // At least as tall as the space, with the group placed in it; taller, and it scrolls.
            // Not `ViewThatFits`, which would build the submenu twice, sheets and all.
            GeometryReader { space in
                let sideBySide = Self.isWide(space.size)
                let place = Alignment(
                    horizontal: .center, vertical: sideBySide ? .center : .menuGroup)
                let scale = MenuScale.scale(for: space.size, sideBySide: sideBySide)
                ScrollView {
                    logoAndButtons(sideBySide: sideBySide)
                        .environment(\.menuScale, scale)
                        .environment(\.menuMorphs, morphs)
                        .environment(\.menuLeaving, leaving)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .frame(
                            maxWidth: .infinity, minHeight: space.size.height,
                            alignment: place)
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
                                .font(.system(size: 17, weight: .semibold, design: .serif))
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
                    go(to: .main)
                } label: {
                    HStack(spacing: 4) {
                        TopBarIcon(systemName: "chevron.backward")
                        TopBarTitle(pageTitle)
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

    /// Opens `next`: the page fades but for the button that stays, then that button turns into
    /// its counterpart as the next page comes in (`MenuMorph`). The page leaving keeps the look it
    /// had as it goes, faded, since SwiftUI no longer updates a view it is taking away.
    private func go(to next: Page) {
        guard next != page else { return }
        withAnimation(.easeOut(duration: 0.12)) {
            leaving = page == .main ? next : page
        } completion: {
            withAnimation(.snappy) {
                page = next
                leaving = nil
            }
        }
    }

    /// Wider than tall, and wide enough for the logo beside the buttons.
    private static func isWide(_ size: CGSize) -> Bool {
        size.width > size.height && size.width >= 720
    }

    /// The logo over the buttons, or beside them. One layout that changes its arrangement, so
    /// turning an iPad keeps the buttons, and any sheet they show, as they are.
    private func logoAndButtons(sideBySide: Bool) -> some View {
        LogoAndButtons(sideBySide: sideBySide, isMain: page == .main) {
            MenuHeader(isMain: page == .main)
        } buttons: {
            buttons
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
                open: go(to:),
                onPlay: onPlay)
        }
    }
}

/// The logo and the buttons in one layout, a gap apart that grows with `menuScale`.
private struct LogoAndButtons<Header: View, Buttons: View>: View {
    let sideBySide: Bool
    let isMain: Bool
    @ViewBuilder let header: Header
    @ViewBuilder let buttons: Buttons

    @Environment(\.menuScale) private var scale

    var body: some View {
        let layout = sideBySide
            ? AnyLayout(HStackLayout(spacing: (isMain ? 72 : 56) * scale))
            : AnyLayout(VStackLayout(spacing: (isMain ? 44 : 30) * scale))
        layout {
            header
            buttons
                .frame(maxWidth: MenuButtonLabel.width * scale)
        }
    }
}

/// The king and the title: full size on the main menu, smaller under a submenu.
private struct MenuHeader: View {
    let isMain: Bool

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 4 * scale) {
            Image("king_stencil")
                .resizable()
                .scaledToFit()
                .frame(height: (isMain ? 136 : 72) * scale)
                .colorInvertIfDarkMode(colorScheme: colorScheme)
            PulsingTitleText(
                fontSize: (isMain ? 40 : 30) * scale,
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
