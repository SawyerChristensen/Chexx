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
/// and under it Back and the game in progress, where the main menu has Pass & Play and Online.
struct SinglePlayerMenu: View {
    let hasSavedGame: Bool
    /// Back to the main menu.
    let back: () -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    var body: some View {
        MenuButtonStack {
            NavigationLink(destination: GameScreen(setup: .cpu(resume: false)).onAppear(perform: onPlay)) {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Menu.newGame)
            .morphs(as: .featured)

            MenuPair {
                MenuBackButton(action: back)
                if hasSavedGame {
                    ResumeLink(setup: .cpu(resume: true), onPlay: onPlay)
                }
            }
        }
    }
}

/// Resume, at the right of the pair under New Game, where the main menu has Online.
struct ResumeLink: View {
    let setup: GameSetup
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    var body: some View {
        NavigationLink(destination: GameScreen(setup: setup).onAppear(perform: onPlay)) {
            MenuButtonLabel("Resume", size: .regular, style: .outlined)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Menu.resumeGame)
        .morphs(as: .trailing)
    }
}
