import HexChessCore

/// Replies for the first move of a game, when nearly every move is as good as another. They save
/// time and make games differ.
package struct OpeningBook: Sendable {
    /// White's choices.
    let openings: [String]
    /// Whether Black answers a pawn's first push with the same push on the same file.
    let mirrorsPawnPushes: Bool

    private static let books: [Variant.ID: OpeningBook] = [
        Variant.glinski.id: OpeningBook(
            openings: ["e4 e5", "e4 e6", "f5 f6", "g4 g5", "g4 g6"], mirrorsPawnPushes: true),
    ]

    package static func move(for game: Game, using random: inout some RandomNumberGenerator) -> Move? {
        guard let book = books[game.variant.id] else { return nil }
        let legal = game.position.legalMoves()
        switch game.moves.count {
        case 0 where game.position == Position(game.variant):
            return book.openings.compactMap { move($0, game.board) }.filter(legal.contains)
                .randomElement(using: &random)
        case 1 where book.mirrorsPawnPushes:
            return mirrored(game, legal)
        default:
            return nil
        }
    }

    private static func move(_ text: String, _ board: BoardShape) -> Move? {
        let names = text.split(separator: " ")
        guard let from = board.cell(named: names[0]), let to = board.cell(named: names[1]) else { return nil }
        return Move(from: from, to: to)
    }

    private static func mirrored(_ game: Game, _ legal: [Move]) -> Move? {
        guard let last = game.lastMove, game.variant.rules.isPawn[Int(last.piece.code)] else { return nil }
        let board = game.board
        func length(_ move: Move) -> Int { abs(board.rank(of: move.from) - board.rank(of: move.to)) }
        return legal.first { move in
            game.position[move.from].map { game.variant.rules.isPawn[Int($0.code)] } == true
                && board.file(of: move.from) == board.file(of: last.move.from)
                && board.file(of: move.to) == board.file(of: move.from)
                && length(move) == length(last.move)
        }
    }
}
