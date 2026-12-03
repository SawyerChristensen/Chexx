import HexChessCore
import HexChessTestSupport
import Testing

/// What McCooey's game does differently from Gliński's, on the same board with the same pieces.
@Suite struct McCooeyTests {
    let mccooey = Variant.mccooey

    func game(white: String, black: String, toMove side: Side = .white) -> Game {
        Game(mccooey, from: Position(mccooey, white: white, black: black, sideToMove: side))
    }

    @Test func startsWithSevenPawnsASide() {
        let start = Position(mccooey)
        for side in Side.allCases {
            let pawns = start.pieces(of: side).filter { $0.piece.kind == .pawn }
            #expect(pawns.count == 7)
            #expect(start.pieces(of: side).count == 16)
        }
        #expect(start.royalCell(of: .white) == mccooey.board.cell(named: "g1"))
        #expect(start.royalCell(of: .black) == mccooey.board.cell(named: "g10"))
        #expect(start[mccooey.board.cell(named: "f8")!] == Piece(.black, .pawn))
        #expect(start[mccooey.board.cell(named: "e9")!] == Piece(.black, .knight))
    }

    @Test func theCentrePawnCannotPushTwo() {
        let start = Position(mccooey)
        #expect(start.destinations(mccooey, from: "f4") == ["f5"])
        #expect(start.destinations(mccooey, from: "e3") == ["e4", "e5"])
        #expect(start.destinations(mccooey, from: "c1") == ["c2", "c3"])

        let black = Position(mccooey, white: "Kg1", black: "Kg10 Pf8 Pe8", sideToMove: .black)
        #expect(black.destinations(mccooey, from: "f8") == ["f7"])
        #expect(black.destinations(mccooey, from: "e8") == ["e6", "e7"])
    }

    /// Along either forward diagonal, as a bishop moves, and never onto the tiles beside it that a
    /// Gliński pawn takes on.
    @Test func pawnsCaptureLikeBishops() {
        let position = Position(mccooey, white: "Kg1 Pe5", black: "Kg10 Nd6 Nf7 Nd5 Nf6")
        #expect(position.destinations(mccooey, from: "e5") == ["d6", "e6", "f7"])
    }

    /// Wikipedia's example: a pawn on d5 takes one that has just gone from e8 to e6.
    @Test func capturesEnPassantAsWikipediaShows() throws {
        let game = try game(white: "Kg1 Pd5", black: "Kg10 Pe8", toMove: .black).playing("e8 e6")
        #expect(game.position.destinations(mccooey, from: "d5") == ["d6", "e7"])

        let record = try #require(try game.playing("d5 e7").lastMove)
        #expect(record.isEnPassant)
        #expect(record.capturedOn == mccooey.board.cell(named: "e6"))
        #expect(record.notation == "dxe7")
    }

    @Test func promotesAtTheEndOfItsFile() {
        let position = Position(mccooey, white: "Kg1 Pg9", black: "Ka6")
        let moves = position.legalMoves(from: mccooey.board.cell(named: "g9")!)
        #expect(moves.map(\.promotion) == [.queen, .rook, .bishop, .knight])
    }

    /// In Gliński's game the side that stalemates wins three quarters.
    @Test func stalemateIsADraw() {
        let stalemate = Outcome.stalemate(by: .white)
        #expect(mccooey.score(of: .white, for: stalemate) == 0.5)
        #expect(mccooey.winner(of: stalemate) == nil)
        #expect(Variant.glinski.winner(of: stalemate) == .white)
        #expect(mccooey.winner(of: .checkmate(winner: .black)) == .black)
    }
}
