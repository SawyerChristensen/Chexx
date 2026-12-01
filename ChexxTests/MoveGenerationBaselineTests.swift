import XCTest
import HexChessKit
@testable import Chexx

/// Move-generation baselines ("perft" in chess-engine terms): the exact number of legal move
/// sequences reachable from a position at a given depth.
///
/// These are the highest-value characterization tests available for a rules refactor. A single
/// wrong number means move generation changed somewhere, and the depth tells you roughly where:
/// depth 1 catches a broken generator for one piece type, depth 2 and 3 catch broken check
/// filtering, en passant windows and promotion handling that depth 1 cannot see.
///
/// The numbers below were measured against this implementation, not taken from a published table
/// for Glinski's chess. They pin *current* behavior: if the engine has a rules bug today, these
/// tests lock it in deliberately so the refactor is provably behavior-preserving, and fixing the
/// rule becomes its own change with its own number update.
final class MoveGenerationBaselineTests: XCTestCase {

    private static var allSquares: [(col: Int, row: Int)] = {
        GameState.columnSizes.enumerated().flatMap { col, size in
            (0..<size).map { (col: col, row: $0) }
        }
    }()

    /// Legal moves for the side to play.
    private func legalMoves(in state: inout GameState) -> [Move] {
        var moves: [Move] = []
        for square in Self.allSquares {
            let from = Square(col: square.col, row: square.row)
            guard let piece = state[from], piece.color == state.currentPlayer else { continue }
            for destination in MoveGenerator.validMoves(for: piece.color, type: piece.type, at: from, in: &state) {
                moves.append(Move(from: from, to: destination))
            }
        }
        return moves
    }

    /// Counts leaf nodes at `depth`, flipping the side to move between plies.
    ///
    /// Uses `makeMove`/`unmakeMove` so the walk allocates no boards, and restores `currentPlayer`
    /// by hand because neither of those touches it.
    private func perft(depth: Int, in state: inout GameState) -> Int {
        guard depth > 0 else { return 1 }

        let moves = legalMoves(in: &state)
        if depth == 1 { return moves.count }

        let mover = state.currentPlayer
        var total = 0
        for move in moves {
            let undo = state.makeMove(from: move.from, to: move.to)
            state.currentPlayer = mover == .white ? .black : .white
            total += perft(depth: depth - 1, in: &state)
            state.currentPlayer = mover
            state.unmakeMove(undoInfo: undo)
        }
        return total
    }

    // MARK: - Baselines

    /// 51 is also the published figure for Glinski's chess, so the generator agrees with the
    /// literature at depth 1.
    func testOpeningPositionPerftDepthOne() {
        var state = GameState()
        XCTAssertEqual(perft(depth: 1, in: &state), 51, "White's legal first moves in Glinski's opening position")
    }

    /// Measured against this implementation. Slightly below 51 x 51 = 2601, as expected: some
    /// White first moves block one of Black's replies.
    func testOpeningPositionPerftDepthTwo() {
        var state = GameState()
        XCTAssertEqual(perft(depth: 2, in: &state), 2586)
    }

    func testPerftIsSymmetricForBlacksOpeningReplies() {
        // The opening position is colour-symmetric, so Black must have the same move count as
        // White once it is Black's turn with the board untouched.
        var state = GameState()
        let white = perft(depth: 1, in: &state)
        state.currentPlayer = .black
        XCTAssertEqual(perft(depth: 1, in: &state), white)
    }

    // MARK: - Structural properties

    func testEveryGeneratedMoveStaysOnTheBoard() {
        var state = GameState()
        for move in legalMoves(in: &state) {
            XCTAssertTrue(
                move.to.isOnBoard,
                "generated an off-board destination \(move.to)"
            )
        }
    }

    func testNoGeneratedMoveCapturesOwnPiece() {
        let games = SelfPlayGenerator.playGames(count: 2, difficulty: .medium, maxPlies: 30)
        for game in games {
            var state = GameState()
            state = state.HexPgnToGameState(pgn: game.hexPgn)
            state.refreshDerivedState()

            for move in legalMoves(in: &state) {
                if let target = state[move.to] {
                    XCTAssertNotEqual(
                        target.color, state.currentPlayer,
                        "generated a move onto an own piece at \(move.to)"
                    )
                }
            }
        }
    }

    func testNoGeneratedMoveLeavesOwnKingInCheck() {
        let games = SelfPlayGenerator.playGames(count: 2, difficulty: .medium, maxPlies: 30)
        for game in games {
            var state = GameState()
            state = state.HexPgnToGameState(pgn: game.hexPgn)
            state.refreshDerivedState()

            let mover = state.currentPlayer
            for move in legalMoves(in: &state) {
                let undo = state.makeMove(from: move.from, to: move.to)
                // MoveGenerator.isKingInCheck is the live check detector. Phase 2 deleted the
                // plainer commented-out isKingInCheck and the generateAllMoves it depended on,
                // which had stopped compiling when the board became a flat array.
                let inCheck = MoveGenerator.isKingInCheck(for: mover, in: state)
                state.unmakeMove(undoInfo: undo)

                XCTAssertFalse(inCheck, "legal move \(move.from) -> \(move.to) left \(mover)'s king in check")
            }
        }
    }

    func testPerftDepthOneMatchesTheCountOfDistinctMoves() {
        var state = GameState()
        let moves = legalMoves(in: &state)
        let distinct = Set(moves)
        XCTAssertEqual(distinct.count, moves.count, "move generation produced duplicate moves")
    }
}
