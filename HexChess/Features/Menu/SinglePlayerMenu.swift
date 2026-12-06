import HexChessUI
import SwiftUI

/// The single-player submenu's options: the variant, the side and the level. Over the page's
/// buttons (`SinglePlayerMenu`), or beside the logo on an iPhone Duo held like a laptop
/// (`MenuLayout`).
struct SinglePlayerOptions: View {
    /// The side the person takes against the CPU.
    @AppStorage(SettingsKey.singlePlayerHumanColor.name) private var side = "white"
    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 18 * scale) {
            VariantPicker()

            MenuOption("Play as") {
                MenuPicker(selection: $side, options: ["white", "black"]) { side in
                    side == "white" ? Text("white") : Text("black")
                }
                .accessibilityIdentifier(A11y.Menu.playAsPicker)
            }

            CPULevelPicker()
        }
        .fadesAsPageLeaves()
    }
}

/// The single-player submenu's buttons, under the options (`SinglePlayerOptions`): a new game,
/// and under it the game in progress, if there is one, with the page's Back where it has one
/// (`MenuBackButton`).
struct SinglePlayerMenu: View {
    let hasSavedGame: Bool
    /// Back to the main menu.
    let back: () -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    @Environment(\.menuHasPageBack) private var hasPageBack

    var body: some View {
        MenuButtonStack {
            Button { play(.cpu(resume: false)) } label: {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.newGame)
            .morphs(as: .featured)

            if hasPageBack || hasSavedGame {
                MenuPair {
                    MenuBackButton(action: back)
                    if hasSavedGame {
                        ResumeButton(setup: .cpu(resume: true), play: play)
                    }
                }
            }
        }
    }
}

/// Resume, in the row under New Game: at the right beside the page's Back, where the main menu has
/// Online, or alone in the middle.
struct ResumeButton: View {
    let setup: GameSetup
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    var body: some View {
        Button { play(setup) } label: {
            MenuButtonLabel("Resume", size: .regular, style: .outlined)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Menu.resumeGame)
        .morphs(as: .trailing)
    }
}
