import HexChessCore
import HexChessUI
import SwiftUI

/// The Pass & Play submenu's buttons, under the variant (`VariantPicker`, which `PlayTab` places
/// as the page's options): a new game, and under it Back and the game in progress, if there is one.
///
/// Shown only when there is something to choose: with one variant and no game to resume, the
/// main menu's Pass & Play button starts a game at once.
struct PassAndPlayMenu: View {
    let hasSavedGame: Bool
    /// Back to the main menu.
    let back: () -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    /// Whether the main menu opens this, rather than starting a game.
    static func offersAChoice(hasSavedGame: Bool) -> Bool {
        hasSavedGame || Variant.all.count > 1
    }

    var body: some View {
        MenuButtonStack {
            NavigationLink(destination: GameScreen(setup: .passAndPlay(resume: false)).onAppear(perform: onPlay)) {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.newGame)
            .morphs(as: .featured)

            MenuPair {
                MenuBackButton(action: back)
                if hasSavedGame {
                    ResumeLink(setup: .passAndPlay(resume: true), onPlay: onPlay)
                }
            }
        }
    }
}
