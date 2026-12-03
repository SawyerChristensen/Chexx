import HexChessUI
import SwiftUI

/// The main menu's buttons, before a submenu is open: Single Player, and Pass & Play and Online
/// side by side under it.
struct MainMenuButtons: View {
    /// Pass & Play opens its submenu when there is a game to resume or a variant to choose;
    /// otherwise it starts a game.
    let hasSavedPassAndPlayGame: Bool
    let open: (PlayTab.Page) -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            // The submenu holds the side picker, so it opens even without a saved game.
            Button {
                open(.singlePlayer)
            } label: {
                MenuButtonLabel("Single Player")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.singlePlayer)

            HStack(spacing: 12) {
                passAndPlay

                Button {
                    open(.online)
                } label: {
                    MenuButtonLabel("Online", size: .regular, style: .outlined, width: nil)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.online)
            }
            .frame(width: MenuButtonLabel.width)
        }
    }

    @ViewBuilder
    private var passAndPlay: some View {
        let label = MenuButtonLabel("Pass & Play", size: .regular, style: .outlined, width: nil)
        if PassAndPlayMenu.offersAChoice(hasSavedGame: hasSavedPassAndPlayGame) {
            Button {
                open(.passAndPlay)
            } label: {
                label
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.passAndPlay)
        } else {
            NavigationLink(destination: GameScreen(setup: .passAndPlay(resume: true)).onAppear(perform: onPlay)) {
                label
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.passAndPlay)
        }
    }
}
