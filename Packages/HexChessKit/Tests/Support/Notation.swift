import HexChessCore

extension Variant {
    /// A move written as tile names, like "g4 g6" or "g9 g10 queen".
    public func move(_ text: String) -> Move {
        let parts = text.split(separator: " ")
        return Move(
            from: board.cell(named: parts[0])!,
            to: board.cell(named: parts[1])!,
            promotion: parts.count > 2 ? pieces.first { $0.name == parts[2] }!.id : nil)
    }
}

extension Game {
    /// Plays moves written like `Variant.move`.
    public func playing(_ moves: String...) throws -> Game {
        var game = self
        for move in moves { game = try game.playing(variant.move(move)).game }
        return game
    }
}

extension Position {
    /// Where the piece on a tile may go, as sorted tile names.
    public func destinations(_ variant: Variant, from name: String) -> [String] {
        let moves = legalMoves(from: variant.board.cell(named: name)!)
        return Set(moves.map { variant.board.name(of: $0.to) }).sorted()
    }
}
