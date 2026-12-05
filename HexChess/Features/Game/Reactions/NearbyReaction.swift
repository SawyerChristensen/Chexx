import HexChessCore

/// Sends each move made here to the device nearby.
@MainActor
struct NearbyReaction: GameReaction {
    let match: NearbyMatch
    let players: Players

    func handle(_ event: GameEvent, in game: Game) {
        // The other side's moves came from their device; only ours go to it.
        if case .moved(let record) = event, players[record.piece.side] == .person {
            match.send(game.moves)
        }
    }
}
