import HexChessCore

/// Sends each move made here to the server, and, when the game ends, the end this device saw,
/// which the server checks against its own before it changes the ratings.
@MainActor
struct OnlineReaction: GameReaction {
    let match: OnlineMatch
    let players: Players

    func handle(_ event: GameEvent, in game: Game) {
        switch event {
        case .moved(let record):
            // The opponent's moves came from the server; only ours go to it.
            if players[record.piece.side] == .person { match.send(record.move, ply: game.moves.count - 1) }
        case .check:
            break
        case .ended(let outcome):
            match.finish(outcome, in: game)
        }
    }
}
