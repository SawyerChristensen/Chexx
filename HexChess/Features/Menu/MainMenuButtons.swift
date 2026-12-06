import HexChessUI
import SwiftUI

/// The main menu's buttons, before a submenu is open: Single Player, and Pass & Play and Online
/// side by side under it. On the Mac, Leaderboard under those, in a row of its own.
struct MainMenuButtons: View {
    /// Pass & Play opens its submenu when there is a game to resume or a variant to choose;
    /// otherwise it starts a game.
    let hasSavedPassAndPlayGame: Bool
    let open: (PlayTab.Page) -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void
    /// Opens the leaderboard, from a button of the menu's own. Nil where the trophy at the top left
    /// opens it (`MenuCornerButton`): everywhere but the Mac.
    var showLeaderboard: (() -> Void)? = nil

    var body: some View {
        MenuButtonStack {
            // The submenu holds the side picker, so it opens even without a saved game.
            Button {
                open(.singlePlayer)
            } label: {
                MenuButtonLabel("Single Player")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.singlePlayer)
            .morphs(as: .featured)

            MenuPair {
                passAndPlay
                    .morphs(as: .leading)

                Button {
                    open(.online)
                } label: {
                    MenuButtonLabel("Online", size: .regular, style: .outlined)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.online)
                .morphs(as: .trailing)
            }

            if let showLeaderboard {
                MenuPair {
                    Button(action: showLeaderboard) {
                        MenuButtonLabel("Leaderboard", size: .regular, style: .outlined)
                    }
                    .crossPlatformHoverEffect()
                    .accessibilityIdentifier(A11y.Menu.leaderboard)
                    .fadesAsPageLeaves()
                }
            }
        }
    }

    private var passAndPlay: some View {
        Button {
            if PassAndPlayMenu.offersAChoice(hasSavedGame: hasSavedPassAndPlayGame) {
                open(.passAndPlay)
            } else {
                play(.passAndPlay(resume: true))
            }
        } label: {
            MenuButtonLabel("Pass & Play", size: .regular, style: .outlined)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Menu.passAndPlay)
    }
}
