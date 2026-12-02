import HexChessCore
import HexChessTestSupport
import Testing

/// The CPU plays moves in place and takes them back; the game makes a new position each time.
/// They must never disagree, in any variant.
@Suite struct MakeUnmakeTests {
    @Test(arguments: Variant.testVariants.map(\.id), 1...6 as ClosedRange<UInt64>)
    func playingInPlaceMatchesPlayingAfresh(id: Variant.ID, seed: UInt64) throws {
        let variant = Variant.testVariants.first { $0.id == id }!
        let moves = MoveStack()
        let board = Position(variant).board()

        try Game.random(variant, seed: seed, plies: 80) { game in
            if let last = game.lastMove { board.make(last.move) }
            let before = Position(board)
            #expect(before == game.position)

            moves.cut(to: 0)
            board.addMoves(to: moves)
            var legal: [Move] = []
            for index in 0..<moves.count {
                let undo = board.make(moves[index])
                let after = Position(board)
                if !board.leftKingInCheck { legal.append(moves[index]) }
                #expect(after == before.applying(moves[index]))
                #expect(after.hash == after.hashFromScratch)
                board.unmake(undo)
                #expect(Position(board) == before && Position(board).hash == before.hash)
            }
            #expect(legal == game.position.legalMoves())

            let undo = board.makeNull()
            #expect(Position(board).hash == Position(board).hashFromScratch)
            board.unmakeNull(undo)
            #expect(Position(board) == before && Position(board).hash == before.hash)
        }
    }

    @Test(arguments: Variant.testVariants.map(\.id))
    func checksAgreeWithTheMovesThatWouldCaptureTheKing(id: Variant.ID) throws {
        let variant = Variant.testVariants.first { $0.id == id }!
        try Game.random(variant, seed: 99, plies: 120) { game in
            for side in Side.allCases {
                let king = game.position.royalCell(of: side)!
                let attackers = game.position.pieces(of: side.opponent).filter { placed in
                    game.position.reach(from: placed.cell).contains(king)
                }
                #expect(game.position.attackers(of: king, by: side.opponent) == attackers.map(\.cell))
            }
        }
    }

    @Test(arguments: Variant.testVariants.map(\.id))
    func capturesAreTheMovesThatTakeOrPromote(id: Variant.ID) throws {
        let variant = Variant.testVariants.first { $0.id == id }!
        try Game.random(variant, seed: 7, plies: 120) { game in
            let board = game.position.board()
            let all = MoveStack(), captures = MoveStack()
            board.addMoves(to: all)
            board.addMoves(.captures, to: captures)
            let expected = (0..<all.count).map { all[$0] }.filter { move in
                let undo = board.make(move)
                defer { board.unmake(undo) }
                return undo.captured != 0 || move.promotion != nil
            }
            #expect(Set((0..<captures.count).map { captures[$0] }) == Set(expected))
        }
    }
}
