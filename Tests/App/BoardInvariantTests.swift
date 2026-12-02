import XCTest
import HexChessKit
@testable import HexChess

/// Characterization tests for the board representation and the state derived from it.
///
/// These exist to pin current behavior before the architecture refactor moves this code around,
/// so they deliberately assert on *observable invariants* rather than on specific positions:
/// index/notation round-tripping, `makeMove`/`unmakeMove` symmetry, and agreement between the
/// incrementally-maintained derived state and a fresh recomputation.
///
/// That last one guards a bug this project has already hit once: material totals, slider counts
/// and the Zobrist hash are updated incrementally by the search's `makeMove`, but real moves write
/// through the board subscript, which maintains none of them (see `refreshDerivedState`'s comment,
/// and "Board-derived state went stale during real play" in TO DO.md). A refactor that reorders
/// who mutates the board is exactly the kind of change that reintroduces it.
final class BoardInvariantTests: XCTestCase {

    // MARK: - Helpers

    /// Every (col, row) on the board, in flat-array order.
    private var allSquares: [(col: Int, row: Int)] {
        GameState.columnSizes.enumerated().flatMap { col, size in
            (0..<size).map { (col: col, row: $0) }
        }
    }

    /// Every legal move for the side to play, as board indices.
    ///
    /// Written out here because `generateAllMoves` in PieceRules.swift is commented out, and the
    /// commented version still iterates the board as if it were nested arrays rather than the flat
    /// array it became.
    private func legalMoves(in state: inout GameState) -> [Move] {
        var moves: [Move] = []
        for square in allSquares {
            let from = Square(col: square.col, row: square.row)
            guard let piece = state[from], piece.color == state.currentPlayer else { continue }
            let destinations = MoveGenerator.validMoves(for: piece.color, type: piece.type, at: from, in: &state)
            moves.append(contentsOf: destinations.map { Move(from: from, to: $0) })
        }
        return moves
    }

    /// The fields `makeMove` maintains incrementally, as one comparable value.
    private func derivedState(of state: GameState) -> [String: UInt64] {
        [
            "whiteMaterial": UInt64(bitPattern: Int64(state.whiteMaterial)),
            "blackMaterial": UInt64(bitPattern: Int64(state.blackMaterial)),
            "whiteSliderCount": UInt64(bitPattern: Int64(state.whiteSliderCount)),
            "blackSliderCount": UInt64(bitPattern: Int64(state.blackSliderCount)),
            "zobristHash": state.zobristHash,
        ]
    }

    /// A snapshot of everything a move is expected to restore on undo.
    private func fullSnapshot(of state: GameState) -> String {
        let board = allSquares.map { square -> String in
            guard let piece = state[square.col, square.row] else { return "-" }
            return "\(piece.color.rawValue.prefix(1))\(piece.type.rawValue)\(piece.hasMoved ? "m" : "")\(piece.isEnPassantTarget ? "e" : "")"
        }.joined(separator: ",")

        return [
            board,
            state.currentPlayer.rawValue,
            state.whiteKingPosition.algebraic,
            state.blackKingPosition.algebraic,
            String(state.whiteMaterial), String(state.blackMaterial),
            String(state.whiteSliderCount), String(state.blackSliderCount),
            String(state.zobristHash),
            state.enPassantSquare?.algebraic ?? "nil",
        ].joined(separator: "|")
    }

    // MARK: - Board indexing

    func testBoardHasNinetyOneTilesAcrossElevenColumns() {
        XCTAssertEqual(GameState.columnSizes, [6, 7, 8, 9, 10, 11, 10, 9, 8, 7, 6])
        XCTAssertEqual(GameState.tileCount, 91)
        XCTAssertEqual(allSquares.count, 91)
        XCTAssertEqual(GameState().board.count, 91)
    }

    func testFlatIndexIsUniqueAndContiguousForEverySquare() {
        let indices = allSquares.map { GameState.boardIndex(col: $0.col, row: $0.row) }
        XCTAssertEqual(Set(indices).count, GameState.tileCount, "boardIndex collided for two squares")
        XCTAssertEqual(indices.min(), 0)
        XCTAssertEqual(indices.max(), GameState.tileCount - 1)
    }

    func testPositionNotationRoundTripsForEverySquare() {
        let state = GameState()
        for square in allSquares {
            let index = UInt8(GameState.boardIndex(col: square.col, row: square.row))
            let notation = state.positionIntToString(index: index)
            XCTAssertEqual(
                state.positionStringToInt(position: notation), index,
                "\(notation) did not survive the index -> notation -> index round trip"
            )
        }
    }

    func testNotationUsesTheGlinskiColumnLettersSkippingJ() {
        // Hexagonal chess labels columns a-f then g-l, skipping "j" to avoid confusion with "i".
        XCTAssertEqual(hexColumns, ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"])
        XCTAssertFalse(hexColumns.contains("j"))

        let state = GameState()
        XCTAssertEqual(state.positionIntToString(index: 0), "a1")
        // The centre column is the tallest, with 11 tiles.
        XCTAssertEqual(state.positionIntToString(index: UInt8(GameState.columnOffsets[5])), "f1")
        XCTAssertEqual(state.positionIntToString(index: UInt8(GameState.tileCount - 1)), "l6")
    }

    // MARK: - Opening position

    func testOpeningPositionIsSymmetricAndFullyStocked() {
        let state = GameState()
        var whiteCount = 0
        var blackCount = 0
        for square in allSquares {
            switch state[square.col, square.row]?.color {
            case .white: whiteCount += 1
            case .black: blackCount += 1
            default: break
            }
        }

        XCTAssertEqual(whiteCount, GameState.startingPieceCountPerSide)
        XCTAssertEqual(blackCount, GameState.startingPieceCountPerSide)
        XCTAssertEqual(state.whiteMaterial, state.blackMaterial, "the opening position should be material-equal")
        XCTAssertEqual(state.whiteSliderCount, state.blackSliderCount)
        XCTAssertEqual(state.currentPlayer, .white)
        XCTAssertEqual(state.gameStatus, "ongoing")
        XCTAssertEqual(state.turnCount, 0)
    }

    func testOpeningDerivedStateMatchesRecomputation() {
        let state = GameState()
        var recomputed = state
        recomputed.refreshDerivedState()
        XCTAssertEqual(derivedState(of: state), derivedState(of: recomputed))
    }

    // MARK: - makeMove / unmakeMove symmetry

    func testUnmakeMoveRestoresEveryFieldForEveryOpeningMove() {
        var state = GameState()
        let before = fullSnapshot(of: state)
        let moves = legalMoves(in: &state)
        XCTAssertFalse(moves.isEmpty, "the opening position should have legal moves")

        for move in moves {
            let undo = state.makeMove(from: move.from, to: move.to)
            state.unmakeMove(undoInfo: undo)

            XCTAssertEqual(
                fullSnapshot(of: state), before,
                "state not restored after make/unmake of \(move.from) -> \(move.to)"
            )
        }
    }

    /// The same symmetry check, but deeper into real games, so it covers captures, promotions and
    /// en passant rather than just quiet opening moves.
    func testUnmakeMoveRestoresEveryFieldThroughoutPlayedGames() throws {
        let games = RecordedGames.prefix(2)

        for game in games {
            var state = GameState()
            state = state.HexPgnToGameState(pgn: game.hexPgn)
            state.refreshDerivedState()

            let before = fullSnapshot(of: state)
            let moves = legalMoves(in: &state)

            for move in moves {
                let undo = state.makeMove(from: move.from, to: move.to)
                state.unmakeMove(undoInfo: undo)
                XCTAssertEqual(
                    fullSnapshot(of: state), before,
                    "state not restored after make/unmake of \(move.from) -> \(move.to)"
                )
            }
        }
    }

    // MARK: - Incremental vs recomputed derived state

    /// Walks a real game move by move the way the search does, checking after every move that the
    /// incrementally-updated derived state still agrees with a recomputation from the board.
    func testIncrementalDerivedStateTracksTheBoardThroughAWholeGame() {
        guard let game = RecordedGames.games.first,
              game.hexPgn.count > 1 else {
            return XCTFail("no recorded game to replay")
        }
        let hexPgn = game.hexPgn

        var state = GameState()
        var ply = 0

        // HexPgn is a variant byte followed by two bytes per move.
        for pair in stride(from: 1, to: hexPgn.count - 1, by: 2) {
            guard let from = Square(algebraic: state.positionIntToString(index: hexPgn[pair])) else { continue }
            // A promotion adds 91 to 94 to the destination, which only getPromotionPiece can take
            // apart again: see HexPgnCharacterizationTests for why White's lookup is one higher.
            let rawDestination = hexPgn[pair + 1]
            var destination = Int(rawDestination)
            var promotionType = PieceType.queen
            if rawDestination >= 91 {
                let lookup = Int(rawDestination) + (state.currentPlayer == .white ? 1 : 0)
                promotionType = state.getPromotionPiece(for: UInt8(clamping: lookup))?.type ?? .queen
                destination -= Int(promotionType.hexPgnPromotionOffset)
            }
            guard (0..<GameState.tileCount).contains(destination),
                  let to = Square(algebraic: state.positionIntToString(index: UInt8(destination))) else {
                return XCTFail("ply \(ply + 1): destination byte \(rawDestination) does not decode")
            }

            _ = state.makeMove(from: from, to: to, promotionType: promotionType)
            state.currentPlayer = state.currentPlayer.opponent
            ply += 1

            var recomputed = state
            recomputed.refreshDerivedState()
            XCTAssertEqual(
                derivedState(of: state), derivedState(of: recomputed),
                "derived state drifted from the board after ply \(ply) (\(from) -> \(to))"
            )
        }

        XCTAssertGreaterThan(ply, 0)
    }

    /// Material totals should always equal a straight sum over the board.
    func testMaterialTotalsEqualTheSumOfPiecesOnTheBoard() {
        var state = GameState()
        state = state.HexPgnToGameState(
            pgn: RecordedGames.first.hexPgn
        )
        state.refreshDerivedState()

        var white = 0
        var black = 0
        for square in allSquares {
            guard let piece = state[square.col, square.row] else { continue }
            if piece.color == .white { white += piece.type.materialValue } else { black += piece.type.materialValue }
        }

        XCTAssertEqual(state.whiteMaterial, white)
        XCTAssertEqual(state.blackMaterial, black)
    }
}
