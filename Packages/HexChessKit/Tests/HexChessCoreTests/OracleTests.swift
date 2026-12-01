import HexChess1x
import HexChessCore
import HexChessTestSupport
import Testing

/// Random games through these rules and 1.x's side by side. They may differ in two ways only, both
/// 1.x bugs, both about pawns.
@MainActor @Suite struct OracleTests {
    let glinski = Variant.glinski

    @Test(arguments: 1...12 as ClosedRange<UInt64>)
    func legalMovesDifferOnlyInTheTwoKnownWays(seed: UInt64) throws {
        var oracle = Oracle()
        var played = 0
        var unexplained: [String] = []

        try Game.random(glinski, seed: seed, plies: 120) { game in
            if game.moves.count > played {
                let move = game.moves[played]
                oracle.play(Oracle.Ply(move))
                played += 1
            }
            let new = Set(game.position.legalMoves().map(Oracle.Ply.init))
            let old = Set(oracle.legalMoves())
            for ply in new.symmetricDifference(old) {
                let known = new.contains(ply) ? isLongPush(ply, in: game) : isLateEnPassant(ply, in: game)
                if !known { unexplained.append("ply \(played): \(ply)") }
            }
        }
        #expect(unexplained == [])
        #expect(played > 20)
    }

    /// Allowed now, not in 1.x: a double push by a pawn that captured onto another's start.
    private func isLongPush(_ ply: Oracle.Ply, in game: Game) -> Bool {
        let from = Cell(index: ply.from)
        return isPawn(from, game) && game.records.contains { $0.move.to == from }
            && glinski.board.file(of: from) == glinski.board.file(of: Cell(index: ply.to))
            && abs(ply.to - ply.from) == 2
    }

    /// Allowed in 1.x, not now: an en passant capture too late, sometimes onto an occupied tile.
    private func isLateEnPassant(_ ply: Oracle.Ply, in game: Game) -> Bool {
        let from = Cell(index: ply.from)
        return isPawn(from, game)
            && glinski.board.file(of: from) != glinski.board.file(of: Cell(index: ply.to))
    }

    private func isPawn(_ cell: Cell, _ game: Game) -> Bool { game.position[cell]?.kind == .pawn }
}

extension Oracle.Ply {
    init(_ move: HexChessCore.Move) {
        self.init(
            from: move.from.index, to: move.to.index,
            promotion: move.promotion.flatMap { kind in
                Variant.glinski.pieces.first { $0.id == kind }?.name
            })
    }
}
