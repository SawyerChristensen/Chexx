import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

@Suite struct HexPgnV1Tests {
    /// The test's own plain reader and the real one agree, and writing gives 1.x's bytes back.
    @Test func everyRecordedGameSurvivesByteForByte() throws {
        for v1 in Fixtures.v1Games {
            let moves = try HexPgnV1.moves(from: v1.hexPgn)
            #expect(moves == v1.moves)
            #expect(try HexPgnV1.bytes(for: moves) == v1.hexPgn)
            #expect(try OnlineMoves.field(for: moves) == v1.hexPgn.map(Int.init))
            #expect(try OnlineMoves.moves(from: v1.hexPgn.map(Int.init)) == moves)
        }
    }

    @Test func everyPromotionOfEitherSideIsReadBack() throws {
        let glinski = Variant.glinski
        let board = glinski.board
        for side in Side.allCases {
            let ends = board.allCells.filter { cell in
                let step: HexVector = side == .white ? .up : .down
                return board.cell(at: board.coordinate(of: cell) + step) == nil
            }
            #expect(ends.count == 11)
            for to in ends {
                for kind in glinski.promotion.choices {
                    let opening = side == .white ? [] : [Move(from: Cell(index: 6), to: Cell(index: 7))]
                    let moves = opening + [Move(from: Cell(index: 45), to: to, promotion: kind)]
                    #expect(try HexPgnV1.moves(from: HexPgnV1.bytes(for: moves)) == moves)
                }
            }
        }
    }

    @Test func noMovesAndHalfMoves() throws {
        #expect(try HexPgnV1.moves(from: []) == [])
        #expect(try HexPgnV1.moves(from: [0]) == [])
        #expect(try HexPgnV1.moves(from: [0, 6]) == [])
        #expect(try HexPgnV1.bytes(for: []) == [0])
    }

    @Test func badDataIsRefusedNotCrashedOn() {
        #expect(throws: FormatError.unknownVariant("11")) { try HexPgnV1.moves(from: [11, 6, 8]) }
        #expect(throws: FormatError.self) { try HexPgnV1.moves(from: [0, 200, 8]) }
        #expect(throws: FormatError.self) { try HexPgnV1.moves(from: [0, 6, 255]) }
        #expect(throws: FormatError.self) { try OnlineMoves.moves(from: [0, 6, -1]) }
        #expect(throws: FormatError.self) { try OnlineMoves.moves(from: [0, 6, 256]) }
    }

    @Test func noRandomBytesCrash() {
        var random = SeededGenerator(seed: 1)
        for _ in 0..<5_000 {
            let bytes = [0] + (0..<20).map { _ in UInt8.random(in: 0...255, using: &random) }
            if let moves = try? HexPgnV1.moves(from: bytes) {
                _ = try? Game(.glinski, trusting: moves)
            }
        }
    }
}
