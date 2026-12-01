import HexChessCore

/// The CPU opponent.
///
/// An actor, so that a search can never run on the main thread or beside another search. A search
/// on the main thread would play the same move and freeze the board for as long as it took.
///
/// A running search keeps the actor busy, so stop one by cancelling its task.
public actor CPUPlayer {
    public let level: CPULevel
    private let search: Search
    private let willSearch: @Sendable () -> Void

    public init(level: CPULevel, variant: Variant) {
        self.init(level: level, variant: variant, willSearch: {})
    }

    /// - Parameter willSearch: called where the search runs. For tests.
    package init(level: CPULevel, variant: Variant, willSearch: @escaping @Sendable () -> Void) {
        self.level = level
        self.willSearch = willSearch
        search = Search(variant)
    }

    /// The move to play, or nil if there is none or the task was cancelled before one was found.
    public func move(in game: Game) -> Move? {
        var random = SystemRandomNumberGenerator()
        return move(in: game, using: &random)
    }

    /// The same choices every time, for tests.
    package func move(in game: Game, seed: UInt64) -> Move? {
        var random = SeededGenerator(seed: seed)
        return move(in: game, using: &random)
    }

    private func move(in game: Game, using random: inout some RandomNumberGenerator) -> Move? {
        guard game.outcome == nil, !Task.isCancelled else { return nil }
        if let opening = OpeningBook.move(for: game, using: &random) { return opening }

        willSearch()
        var limits = Search.Limits()
        limits.depth = level.depth
        limits.deadline = .now + level.thinkingTime

        if level.carelessness > 0 {
            return carelessMove(in: game, limits, using: &random)
        }
        let found = search.run(game, limits, using: &random)
        return Task.isCancelled && found?.depth == 0 ? nil : found?.move
    }

    /// Thinks about the player's position until the task is cancelled, so that the reply comes
    /// sooner.
    /// - Parameter cell: the piece the player has picked up, if any.
    public func ponder(on game: Game, pickedUp cell: Cell? = nil) {
        guard game.outcome == nil, !Task.isCancelled else { return }
        willSearch()
        var random = SystemRandomNumberGenerator()
        var limits = Search.Limits()
        limits.firstFrom = cell
        _ = search.run(game, limits, using: &random)
    }

    /// The best of the moves it did not overlook. This still plays with a purpose, which choosing
    /// at random among decent moves does not.
    private func carelessMove(
        in game: Game, _ limits: Search.Limits, using random: inout some RandomNumberGenerator
    ) -> Move? {
        let scored = search.scores(game, limits).shuffled(using: &random)
        guard !Task.isCancelled else { return nil }
        let noticed = scored.filter { _ in Int.random(in: 0..<100, using: &random) >= level.carelessness }
        // Out of time before even one was scored, any move beats none.
        return (noticed.max { $0.score < $1.score } ?? scored.first)?.move
            ?? game.position.legalMoves().randomElement(using: &random)
    }
}
