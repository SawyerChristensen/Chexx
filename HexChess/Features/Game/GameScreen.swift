import HexChessCore
import HexChessUI
import SwiftUI

/// A game being played in the Play tab: how it began, and the controller playing it. Kept by the
/// home screen, as the puzzle is, so that another tab and back finds the game as it was, still
/// going: the CPU still thinking, the online game still listening. It stops only when the player
/// leaves it (`PlayTab`).
struct PlayingGame {
    let setup: GameSetup
    let controller: GameController
}

/// A game, drawn as the Puzzles tab is: the board on the home screen's background, in the Play tab
/// in the menu's place, under the tab's own top bar, whose corner button is then the way out of
/// the game (`PlayTab`). The tab bar stays. The board and what goes with it are a `BoardPage`
/// (`GameTable`): the moves across the top, a bar for each player against the board. When the game
/// ends, a card over it says how (`GameOverCard`).
struct GameScreen: View {
    let game: PlayingGame
    /// Out of the game, back to the menu page it was started from.
    let leave: () -> Void

    @State private var showsResult = false
    @EnvironmentObject private var account: Account

    private var controller: GameController { game.controller }
    private var setup: GameSetup { game.setup }

    var body: some View {
        let seats = GameSeats(
            controller: controller, match: setup.match, nearby: setup.nearbyMatch, account: account)
        ZStack {
            GameTable(controller: controller, seats: seats, nearby: setup.nearbyMatch)
            if showsResult, let outcome = controller.game.outcome {
                result(outcome, seats)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.25), value: showsResult)
        // Initially too: a resumed game that turns out to be over says so at once.
        .onChange(of: controller.game.outcome, initial: true) {
            showsResult = controller.game.outcome != nil
        }
    }

    /// Online and nearby the players are named, there is no rematch, and online the change to the
    /// player's rating appears once the server has it.
    private func result(_ outcome: Outcome, _ seats: GameSeats) -> some View {
        let variant = controller.game.variant
        let isElsewhere = setup.match != nil || setup.nearbyMatch != nil
        return GameOverCard(
            result: outcome.resultText(in: variant, naming: isElsewhere ? seats : nil),
            seats: seats, variant: variant, winner: variant.winner(of: outcome),
            rating: setup.match?.rating.text ?? "",
            rematch: isElsewhere ? nil : { controller.rematch() },
            leave: leave,
            close: { showsResult = false }
        )
        .transition(.opacity)
    }
}

extension GameSetup {
    /// The online game, if this is one.
    var match: OnlineMatch? {
        if case .online(let match) = self { match } else { nil }
    }

    /// The game with someone nearby, if this is one.
    var nearbyMatch: NearbyMatch? {
        if case .nearby(let match) = self { match } else { nil }
    }
}
