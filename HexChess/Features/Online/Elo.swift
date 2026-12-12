import Foundation

/// Ratings, worked out as 1.x works them out, since a 1.x player and a 2.0 player each write their
/// own after a game they played together. Plain arithmetic, so on no actor: a test's default
/// argument may name `start`.
nonisolated enum Elo {
    /// A new player's rating, and the one assumed when a rating cannot be read.
    static let start = 1000
    /// How far one game can move a rating.
    static let kFactor = 32.0

    /// A player's rating after one game.
    ///
    /// - Parameters:
    ///   - rating: theirs as the game began.
    ///   - opponent: the opponent's as the game began.
    ///   - score: 1 for a win, 0.75 for stalemating the opponent, 0.5 for a draw, 0.25 for being
    ///     stalemated, 0 for a loss.
    static func rating(_ rating: Int, against opponent: Int, scoring score: Double) -> Int {
        let expected = 1 / (1 + pow(10, Double(opponent - rating) / 400))
        return Int((Double(rating) + kFactor * (score - expected)).rounded())
    }
}
