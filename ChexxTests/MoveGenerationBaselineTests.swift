import XCTest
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

    /// Legal moves for the side to play, as board indices.
    private func legalMoves(in state: inout GameState) -> [(from: (Int, Int), to: (Int, Int))] {
        var moves: [(from: (Int, Int), to: (Int, Int))] = []
        for square in Self.allSquares {
            guard let piece = state[square.col, square.row], piece.color == state.currentPlayer else { continue }
            for destination in validMovesForPiece(
                at: (square.col, square.row),
                color: piece.color,
                type: piece.type,
                in: &state
            ) {
                moves.append((from: (square.col, square.row), to: destination))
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
            let undo = state.makeMove(
                fromCol: move.from.0, fromRow: move.from.1,
                toCol: move.to.0, toRow: move.to.1
            )
            state.currentPlayer = mover == "white" ? "black" : "white"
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
        state.currentPlayer = "black"
        XCTAssertEqual(perft(depth: 1, in: &state), white)
    }

    // MARK: - Structural properties

    func testEveryGeneratedMoveStaysOnTheBoard() {
        var state = GameState()
        for move in legalMoves(in: &state) {
            XCTAssertTrue(
                isValidPosition(columnToCheck: move.to.0, rowToCheck: move.to.1, in: state),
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
                if let target = state[move.to.0, move.to.1] {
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
                let undo = state.makeMove(
                    fromCol: move.from.0, fromRow: move.from.1,
                    toCol: move.to.0, toRow: move.to.1
                )
                // isKingInCheckUsingKingSight is the live check detector; the plainer
                // isKingInCheck in PieceRules.swift is commented out, along with the
                // generateAllMoves it depends on (which no longer compiles against the
                // flat board array anyway).
                let inCheck = isKingInCheckUsingKingSight(for: mover, in: &state).0
                state.unmakeMove(undoInfo: undo)

                XCTAssertFalse(inCheck, "legal move \(move.from) -> \(move.to) left \(mover)'s king in check")
            }
        }
    }

    func testPerftDepthOneMatchesTheCountOfDistinctMoves() {
        var state = GameState()
        let moves = legalMoves(in: &state)
        let distinct = Set(moves.map { "\($0.from.0),\($0.from.1)->\($0.to.0),\($0.to.1)" })
        XCTAssertEqual(distinct.count, moves.count, "move generation produced duplicate moves")
    }
}
