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
/// ends, a card over it says how (`GameOverCard`); put away, it comes back at the checkered flag
/// under the board. A game opened from its link (`GameReplay`) is there to be looked at: the board
/// is not covered, and its card waits at the flag.
struct GameScreen: View {
    let game: PlayingGame
    /// Out of the game, back to the menu page it was started from.
    let leave: () -> Void

    @State private var showsResult = false
    /// A mate just made keeps the card back until its king has toppled (`BoardView.checkmateTime`).
    @State private var resultWait: Task<Void, Never>?
    @EnvironmentObject private var account: Account
    @Environment(SharePlayLobby.self) private var sharePlay

    private var controller: GameController { game.controller }
    private var setup: GameSetup { game.setup }

    var body: some View {
        let seats = setup.replay.map(GameSeats.init(replay:)) ?? GameSeats(
            controller: controller, match: setup.match, nearby: setup.nearbyMatch, account: account)
        ZStack {
            GameTable(controller: controller, seats: seats, nearby: setup.nearbyMatch) {
                showsResult = true
            }
            if showsResult, let outcome = controller.game.outcome {
                result(outcome, seats)
                    // Over the table while it fades out too: a view leaving a `ZStack` by a
                    // transition is drawn behind the views still in it unless it says otherwise,
                    // and at View Board the card and its dimming dropped under the board for
                    // their fade, only their corners showing round it (Sawyer, December 2026).
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.25), value: showsResult)
        // Initially too: a resumed game that turns out to be over says so at once.
        .onChange(of: controller.game.outcome, initial: true) { before, outcome in
            resultWait?.cancel()
            let shows = outcome != nil && setup.replay == nil
            // A mate made just now is seen first: its king hops, lands on its side and its tile
            // turns red, where the card would cover it.
            guard shows, case .checkmate = outcome, before == nil else {
                showsResult = shows
                return
            }
            resultWait = Task {
                try? await Task.sleep(for: BoardView.checkmateTime)
                if !Task.isCancelled { showsResult = controller.game.outcome != nil }
            }
        }
        .onDisappear { resultWait?.cancel() }
    }

    /// Where the same players can start again: at this device, or on a FaceTime call, where a
    /// rematch is a new game for both, the other's phone brought to it as to the first.
    private var rematch: (() -> Void)? {
        if let nearby = setup.nearbyMatch {
            guard nearby.isSharePlay, !nearby.opponentLeft, sharePlay.isOnCall else { return nil }
            return sharePlay.start
        }
        guard setup.match == nil, setup.replay == nil else { return nil }
        return controller.rematch
    }

    /// Online and nearby the players are named, online and over Bluetooth there is no rematch, and
    /// online the change to the player's rating appears once the server has it. A game opened from
    /// its link is theirs too.
    private func result(_ outcome: Outcome, _ seats: GameSeats) -> some View {
        let variant = controller.game.variant
        let isElsewhere = setup.match != nil || setup.nearbyMatch != nil || setup.replay != nil
        let result = outcome.resultText(in: variant, naming: isElsewhere ? seats : nil)
        let transcript = GameTranscript(controller.game, seats: seats, result: result)
        return GameOverCard(
            result: result, seats: seats, variant: variant, winner: variant.winner(of: outcome),
            rating: setup.match?.rating.text ?? "",
            share: transcript.link.map { GameShare(link: $0, subject: transcript.title) },
            rematch: rematch,
            newGame: leave,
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

    /// The finished game opened from its link, if this is one.
    var replay: GameReplay? {
        if case .replay(let replay) = self { replay } else { nil }
    }
}
