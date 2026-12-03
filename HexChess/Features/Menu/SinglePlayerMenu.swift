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

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 18) {
                VariantPicker()

                MenuOption("Play as") {
                    Picker("Play as", selection: $side) {
                        Text("white").tag("white")
                        Text("black").tag("black")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .accessibilityIdentifier(A11y.Menu.playAsPicker)
                }

                CPULevelPicker()
            }

            VStack(spacing: 12) {
                NavigationLink(destination: GameScreen(setup: .cpu(resume: false)).onAppear(perform: onPlay)) {
                    MenuButtonLabel("New Game")
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.newGame)

                if hasSavedGame {
                    NavigationLink(destination: GameScreen(setup: .cpu(resume: true)).onAppear(perform: onPlay)) {
                        MenuButtonLabel("Resume", size: .regular, style: .outlined)
                    }
                    .crossPlatformHoverEffect()
                    .accessibilityIdentifier(A11y.Menu.resumeGame)
                }
            }
        }
    }
}
