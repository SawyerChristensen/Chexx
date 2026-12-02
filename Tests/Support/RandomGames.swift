import HexChessCore

extension Game {
    /// The games reached by playing random moves, start included.
    public static func random(
        _ variant: Variant, seed: UInt64, plies: Int, visit: (Game) throws -> Void
    ) throws {
        var random = SeededGenerator(seed: seed)
        var game = Game(variant)
        try visit(game)
        for _ in 0..<plies {
            guard game.outcome == nil,
                  let move = game.position.legalMoves().randomElement(using: &random) else { return }
            game = try game.playing(move).game
            try visit(game)
        }
    }
}
