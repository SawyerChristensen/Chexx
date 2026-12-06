import HexChessCore
import HexChessUI
import SwiftUI

/// The Pass & Play submenu's buttons, under the variant (`VariantPicker`, which `PlayTab` places
/// as the page's options): a new game, and under it the game in progress, if there is one, with the
/// page's Back where it has one (`MenuBackButton`).
///
/// Shown only when there is something to choose: with one variant and no game to resume, the
/// main menu's Pass & Play button starts a game at once.
struct PassAndPlayMenu: View {
    let hasSavedGame: Bool
    /// Back to the main menu.
    let back: () -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    @Environment(\.menuHasPageBack) private var hasPageBack

    /// Whether the main menu opens this, rather than starting a game.
    static func offersAChoice(hasSavedGame: Bool) -> Bool {
        hasSavedGame // || Variant.all.count > 1, once variants can be switched (`VariantPicker`)
    }

    var body: some View {
        MenuButtonStack {
            Button { play(.passAndPlay(resume: false)) } label: {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.newGame)
            .morphs(as: .featured)

            if hasPageBack || hasSavedGame {
                MenuPair {
                    MenuBackButton(action: back)
                    if hasSavedGame {
                        ResumeButton(setup: .passAndPlay(resume: true), play: play)
                    }
                }
            }
        }
    }
}
