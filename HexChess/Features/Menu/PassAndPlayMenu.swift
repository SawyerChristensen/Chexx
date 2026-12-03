import HexChessCore
import HexChessUI
import SwiftUI

/// The Pass & Play submenu: the variant, then a new game or the one in progress.
///
/// Shown only when there is something to choose: with one variant and no game to resume, the
/// main menu's Pass & Play button starts a game at once.
struct PassAndPlayMenu: View {
    let hasSavedGame: Bool
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    /// Whether the main menu opens this, rather than starting a game.
    static func offersAChoice(hasSavedGame: Bool) -> Bool {
        hasSavedGame || Variant.all.count > 1
    }

    var body: some View {
        VStack {
            VariantPicker()
                .padding(4)

            NavigationLink(destination: GameScreen(setup: .passAndPlay(resume: false)).onAppear(perform: onPlay)) {
                MenuButtonLabel("New Game")
            }
            .crossPlatformHoverEffect()
            .padding(8)
            .accessibilityIdentifier(A11y.Menu.newGame)

            if hasSavedGame {
                NavigationLink(destination: GameScreen(setup: .passAndPlay(resume: true)).onAppear(perform: onPlay)) {
                    MenuButtonLabel("Resume")
                }
                .crossPlatformHoverEffect()
                .padding(8)
                .accessibilityIdentifier(A11y.Menu.resumeGame)
            }
        }
    }
}
