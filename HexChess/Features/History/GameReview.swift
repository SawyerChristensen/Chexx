import HexChessCore
import HexChessFormats
import Observation
import SwiftUI

/// A game from the player's history (`GameRecord`), to step through: played again from its moves,
/// from the side the player had, with nothing reacting to it (`ReplayMode`), so that looking at it
/// saves, earns and counts nothing.
@MainActor
@Observable
final class GameReview {
    let record: GameRecord
    /// Holds the game and what the board shows of it. Never started: nobody is to move in it.
    let controller: GameController
    /// The photo a friend played online has now, once the server has answered. No one else's is
    /// asked for: a stranger's from Random Match is not shown, and its record has no id to ask by.
    private(set) var opponentPhoto: PlayerPhoto?

    /// Nil for a record whose moves are no game.
    init?(_ record: GameRecord) {
        guard let game = try? record.game() else { return nil }
        self.record = record
        controller = GameController(game: game, mode: ReplayMode(from: record.side ?? .white), reactions: [])
    }

    /// - Parameter profile: a player as the server knows them, by their id (`OnlineLobby.profile(of:)`).
    func findOpponent(profile: (String) async -> PlayerProfile?) async {
        guard opponentPhoto == nil, case .online(let player, _, _) = record.opponent, let id = player.id else { return }
        opponentPhoto = await profile(id)?.photo
    }

    /// What Share sends: the game's link, as its game-over card's Share would have (`GameShare`).
    /// Nil for a game never finished, which no link carries (`SharedGame`).
    func share(naming seats: GameSeats) -> GameShare? {
        let game = controller.game
        guard let outcome = game.outcome else { return nil }
        let transcript = GameTranscript(
            game, seats: seats, result: outcome.resultText(in: game.variant, naming: seats))
        return transcript.link.map { GameShare(link: $0, subject: transcript.title) }
    }
}

/// A past game, in the Profile tab in the profile's place: the same table as a game being played
/// (`GameTable`), the player's side at the bottom, stepped through by the buttons under the board
/// and by its moves. No piece can be picked up, and there is no card for how it ended: the bars
/// have the score, and Share, which the card would have, is before the buttons that step. It opens
/// as the game was left.
struct GameReviewPage: View {
    let review: GameReview

    @EnvironmentObject private var account: Account
    @Environment(OnlineLobby.self) private var lobby

    var body: some View {
        let seats = GameSeats(review: review, account: account)
        GameTable(
            controller: review.controller, seats: seats, showResult: nil, share: review.share(naming: seats))
            .task { await review.findOpponent(profile: lobby.profile(of:)) }
    }
}
