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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack {
            VariantPicker()
                .padding(4)

            VStack(spacing: 6) {
                Text("Play as")
                    .font(.system(size: 20, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                Picker("Play as", selection: $side) {
                    Text("white").tag("white")
                    Text("black").tag("black")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 273)
                .accessibilityIdentifier(A11y.Menu.playAsPicker)
            }
            .padding(8)

            CPULevelPicker()
                .padding(8)

            NavigationLink(destination: GameScreen(setup: .cpu(resume: false)).onAppear(perform: onPlay)) {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .padding(8)
            .accessibilityIdentifier(A11y.Menu.newGame)

            if hasSavedGame {
                NavigationLink(destination: GameScreen(setup: .cpu(resume: true)).onAppear(perform: onPlay)) {
                    MenuButtonLabel("Resume")
                }
                .crossPlatformHoverEffect()
                .padding(8)
                .accessibilityIdentifier(A11y.Menu.resumeGame)
            }
        }
    }
}
