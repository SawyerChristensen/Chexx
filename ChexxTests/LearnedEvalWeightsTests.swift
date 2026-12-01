import XCTest
import HexChessKit
@testable import Chexx

/// Covers the offline-trained piece-square-table evaluator (LearnedEvalWeights) and the
/// GameCPU.useLearnedEvaluation feature flag that gates it, added in the "Add AI components to
/// CPU?" section of TO DO.md.
final class LearnedEvalWeightsTests: XCTestCase {
    func testWeightTableHasAllPieceTypesForBothColorsWithOneWeightPerSquare() {
        for color in PieceColor.allCases {
            let colorTable = LearnedEvalWeights.weights[color]
            XCTAssertNotNil(colorTable, "Missing weight table for color \(color)")

            for pieceType in PieceType.allCases {
                let squareWeights = colorTable?[pieceType]
                XCTAssertEqual(squareWeights?.count, GameState.tileCount, "\(color) \(pieceType) should have one weight per board square")
            }
        }
    }

    func testGameCPUDefaultsToMaterialOnlyEvaluation() {
        let cpu = GameCPU(difficulty: .medium)
        XCTAssertFalse(cpu.useLearnedEvaluation)
    }

    func testMinimaxSearchCompletesWithLearnedEvaluationEnabled() {
        var state = GameState()
        // Play one move each so the position is past the opening book and findMove really searches
        _ = state.makeMove(from: Square(col: 9, row: 0), to: Square(col: 9, row: 1)) // k1-k2
        state.addMoveToHexPgn(from: "k1", to: "k2", promotionOffset: 0)
        _ = state.makeMove(from: Square(col: 9, row: 6), to: Square(col: 9, row: 5)) // k7-k6
        state.addMoveToHexPgn(from: "k7", to: "k6", promotionOffset: 0)
        state.currentPlayer = .white
        let cpu = GameCPU(difficulty: .medium)
        cpu.useLearnedEvaluation = true

        let move = cpu.findMove(gameState: &state)

        XCTAssertNotNil(move, "GameCPU should still return a legal move from the starting position with the learned evaluator enabled")
    }
}
