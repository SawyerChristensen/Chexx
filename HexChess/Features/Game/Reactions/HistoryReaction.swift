import HexChessCore
import HexChessFormats

/// Keeps the game in the player's history (`GameHistory`), in a file of its own written at every
/// move, so that one left in the middle is there as well as one played out. A game picked up again
/// goes on in the file it was in; a rematch begins another. One that ends goes to the player's other
/// devices at once (`HistoryCloud`); one left in the middle, as the app is left.
@MainActor
final class HistoryReaction: GameReaction {
    private let mode: any GameMode
    private let history: GameHistory
    private let cloud: HistoryCloud?
    /// The game's file as last written; nil before the first move.
    private var record: GameRecord?

    /// - Parameter game: the game the screen opens on. One with moves in it is being picked up
    ///   again, and online it may have gone on, or ended, since this device last saw it.
    init(mode: any GameMode, opening game: Game, history: GameHistory, cloud: HistoryCloud? = nil) {
        self.mode = mode
        self.history = history
        self.cloud = cloud
        guard !game.moves.isEmpty, let opponent = mode.recordedOpponent else { return }
        record = history.game(leadingTo: game.moves, against: opponent, as: side)
        keep(game)
    }

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved:
            // The first move of a rematch: a new game.
            if game.records.count == 1 { record = nil }
            keep(game)
        case .check:
            break
        case .ended:
            // Given up before a move was made, there is nothing to look back at.
            guard !game.moves.isEmpty else { return }
            keep(game)
            cloud?.sync()
        }
    }

    func tookBack(to game: Game) {
        guard game.moves.isEmpty else { return keep(game) }
        if let record { history.remove(record) }
        record = nil
    }

    /// Nil where both sides are played here.
    private var side: Side? {
        let sides = mode.players.localSides
        return sides.count == 1 ? sides.first : nil
    }

    private func keep(_ game: Game) {
        guard let opponent = mode.recordedOpponent else { return }
        record = history.keep(game, as: record, against: opponent, side: side)
    }
}
