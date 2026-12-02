import HexChessCore
import Testing
@testable import HexChessUI

struct PlacedPieceTests {
    @Test func startsWhereThePiecesStart() {
        let placed = Game(.glinski).placedPieces
        #expect(placed.count == 36)
        #expect(placed.allSatisfy { $0.id == $0.cell })
    }

    /// Through a few hundred random moves with captures, en passant and promotion, every piece keeps
    /// its identity and is where the rules say.
    @Test(arguments: 1...20 as ClosedRange<UInt64>)
    func followsEveryPiece(seed: UInt64) throws {
        var expected = Dictionary(
            uniqueKeysWithValues: Game(.glinski).position.pieces.map { ($0.cell, $0.cell) })

        for game in randomGame(seed: seed, plies: 200).dropFirst() {
            let record = try #require(game.lastMove)
            if let captured = record.capturedOn { expected[captured] = nil }
            expected[record.move.to] = expected.removeValue(forKey: record.move.from)

            let placed = game.placedPieces
            #expect(placed.count == expected.count)
            for piece in placed {
                #expect(expected[piece.cell] == piece.id)
                #expect(game.position[piece.cell] == piece.piece)
            }
        }
    }

    @Test func orderDoesNotChange() {
        var earlier = Game(.glinski).placedPieces.map(\.id)
        for game in randomGame(seed: 5, plies: 100) {
            let ids = game.placedPieces.map(\.id)
            #expect(ids == earlier.filter(Set(ids).contains))
            earlier = ids
        }
    }

    @Test func aPawnKeepsItsIdentityWhenPromoted() throws {
        let start = Game(.glinski, from: Position(.glinski, white: "Kg1 Pf10", black: "Kb4"))
        let f10 = start.board.cell(named: "f10")!
        let f11 = start.board.cell(named: "f11")!
        let game = try start.playing(Move(from: f10, to: f11, promotion: .queen)).game
        let queen = try #require(game.placedPieces.first { $0.cell == f11 })
        #expect(queen.id == f10)
        #expect(queen.piece == Piece(.white, .queen))
    }
}
