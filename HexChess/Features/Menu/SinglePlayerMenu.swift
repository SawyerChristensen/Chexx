import HexChessUI
import SwiftUI

/// The single-player submenu: the variant, the side and the level, then a new game or the one in
/// progress.
struct SinglePlayerMenu: View {
    let hasSavedGame: Bool
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    /// The side the person takes against the CPU.
    @AppStorage(SettingsKey.singlePlayerHumanColor.name) private var side = "white"
    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 28 * scale) {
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

            VStack(spacing: 12 * scale) {
                NavigationLink(destination: GameScreen(setup: .cpu(resume: false)).onAppear(perform: onPlay)) {
                    MenuButtonLabel("New Game")
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.newGame)
                .morphs(as: .singlePlayer)

                if hasSavedGame {
                    NavigationLink(destination: GameScreen(setup: .cpu(resume: true)).onAppear(perform: onPlay)) {
                        MenuButtonLabel("Resume", size: .regular, style: .outlined)
                    }
                    .crossPlatformHoverEffect()
                    .accessibilityIdentifier(A11y.Menu.resumeGame)
                    .fadesAsPageLeaves()
                }
            }
        }
    }
}
