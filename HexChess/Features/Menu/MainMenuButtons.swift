import HexChessUI
import SwiftUI

/// The three buttons of the main menu, before a submenu is open.
struct MainMenuButtons: View {
    /// Pass & Play opens its submenu when there is a game to resume or a variant to choose;
    /// otherwise it starts a game.
    let hasSavedPassAndPlayGame: Bool
    let open: (MainMenuView.Page) -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    var body: some View {
        VStack {
            // The submenu holds the side picker, so it opens even without a saved game.
            Button {
                open(.singlePlayer)
            } label: {
                MenuButtonLabel("Single Player")
            }
            .crossPlatformHoverEffect()
            .padding(8)
            .accessibilityIdentifier(A11y.Menu.singlePlayer)

            if PassAndPlayMenu.offersAChoice(hasSavedGame: hasSavedPassAndPlayGame) {
                Button {
                    open(.passAndPlay)
                } label: {
                    MenuButtonLabel("Pass & Play")
                }
                .crossPlatformHoverEffect()
                .padding(8)
                .accessibilityIdentifier(A11y.Menu.passAndPlay)
            } else {
                NavigationLink(destination: GameScreen(setup: .passAndPlay(resume: true)).onAppear(perform: onPlay)) {
                    MenuButtonLabel("Pass & Play")
                }
                .crossPlatformHoverEffect()
                .padding(8)
                .accessibilityIdentifier(A11y.Menu.passAndPlay)
            }

            Button {
                open(.online)
            } label: {
                MenuButtonLabel("Online")
            }
            .crossPlatformHoverEffect()
            .padding(8)
            .accessibilityIdentifier(A11y.Menu.online)
        }
    }
}
