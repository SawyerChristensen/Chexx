import HexChessCore

/// Asks for an App Store review after someone here beats the CPU or another person, online or
/// nearby. Not after pass and play, where there is no telling whose win it was.
@MainActor
struct ReviewReaction: GameReaction {
    let players: Players
    let reviews: any ReviewPrompting

    func handle(_ event: GameEvent, in game: Game) {
        guard case .ended(let outcome) = event, let winner = game.variant.winner(of: outcome),
              players[winner] == .person, players[winner.opponent] != .person else { return }
        reviews.requestReview(showing: outcome)
    }
}
