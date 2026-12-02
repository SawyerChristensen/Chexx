import XCTest
import HexChessKit
@testable import HexChess

/// Characterization tests for the HexPgn move encoding — the format every saved game, every
/// online move and every resumed game passes through.
///
/// The encoding is a single variant byte followed by two bytes per move: origin tile index, then
/// destination tile index plus a promotion offset of 91/92/93/94 for queen/rook/bishop/knight.
///
/// Decoding a promotion is the fragile part, and it is currently spelled out three times: in
/// `GameState.HexPgnToGameState`, again in `GameScene.applyHexPgn`, and the encoding side again in
/// `SelfPlayGenerator`. All three consult `getPromotionPiece(for:)`, which matches the byte against
/// four hardcoded 12-element arrays and, for White only, looks the byte up *plus one*.
///
/// That `+1` is not arbitrary, and the reason is written down nowhere: White promotes on the last
/// row of a column while Black promotes on row 0, and because `columnOffsets[i + 1]` is by
/// definition `columnOffsets[i] + columnSizes[i]`, White's promotion tile in column `i` is always
/// exactly one less than Black's in column `i + 1`. So Black's lookup table serves both colors if
/// White's byte is shifted by one — which is also why the tables carry a twelfth entry for a
/// column that does not exist, covering White's final column.
///
/// `testPromotionTablesSatisfyTheOffByOneIdentity` pins that identity directly, so a refactor that
/// "cleans up" the magic arrays without understanding them fails here instead of silently
/// promoting pawns to the wrong piece.
final class HexPgnCharacterizationTests: XCTestCase {

    private static let promotionOffsets: [(type: PieceType, offset: UInt8)] = [
        (.queen, 91), (.rook, 92), (.bishop, 93), (.knight, 94),
    ]

    /// The tile index a pawn of each color promotes on, per column.
    private func promotionIndex(color: PieceColor, column: Int) -> Int {
        let offset = GameState.columnOffsets[column]
        return color == .white ? offset + GameState.columnSizes[column] - 1 : offset
    }

    private var allSquares: [(col: Int, row: Int)] {
        GameState.columnSizes.enumerated().flatMap { col, size in
            (0..<size).map { (col: col, row: $0) }
        }
    }

    private func boardDescription(of state: GameState) -> String {
        allSquares.map { square in
            guard let piece = state[square.col, square.row] else { return "-" }
            return "\(piece.color.rawValue.prefix(1))\(piece.type.rawValue.prefix(2))"
        }.joined(separator: ",")
    }

    // MARK: - Tile index encoding

    func testEveryTileIndexEncodesAndDecodesToItself() {
        let state = GameState()
        for square in allSquares {
            let index = UInt8(GameState.boardIndex(col: square.col, row: square.row))
            let notation = state.positionIntToString(index: index)
            XCTAssertEqual(state.positionStringToInt(position: notation), index, "round trip failed for \(notation)")
        }
    }

    func testUnparseableNotationDecodesToZeroRatherThanCrashing() {
        // Current behavior, worth pinning: the encoder returns index 0 ("a1") for junk input
        // instead of failing, so a malformed move silently becomes a move from a1.
        let state = GameState()
        XCTAssertEqual(state.positionStringToInt(position: ""), 0)
        XCTAssertEqual(state.positionStringToInt(position: "z9"), 0)
        XCTAssertEqual(state.positionStringToInt(position: "j1"), 0, "j is not a Glinski column letter")
    }

    // MARK: - Promotion decoding

    /// The identity the White `+1` lookup depends on.
    func testPromotionTablesSatisfyTheOffByOneIdentity() {
        for column in 0..<(GameState.columnSizes.count - 1) {
            XCTAssertEqual(
                promotionIndex(color: .white, column: column) + 1,
                promotionIndex(color: .black, column: column + 1),
                "White's promotion tile in column \(column) must be one below Black's in column \(column + 1) "
                + "for getPromotionPiece's White +1 lookup to work"
            )
        }
    }

    func testEveryPromotionPieceDecodesForEveryColumnAndColor() {
        var state = GameState()

        for color in PieceColor.allCases {
            state.currentPlayer = color
            for column in 0..<GameState.columnSizes.count {
                let destination = UInt8(promotionIndex(color: color, column: column))

                for (type, offset) in Self.promotionOffsets {
                    let encoded = destination + offset
                    // HexPgnToGameState looks White's byte up one higher; see the type comment.
                    let lookup = color == .white ? encoded + 1 : encoded

                    let decoded = state.getPromotionPiece(for: lookup)
                    XCTAssertEqual(
                        decoded?.type, type,
                        "\(color) promoting to \(type) on column \(column) (byte \(encoded)) decoded as "
                        + "\(decoded?.type.rawValue ?? "nil")"
                    )
                    XCTAssertEqual(decoded?.color, color)
                }
            }
        }
    }

    func testNonPromotionBytesDecodeToNoPromotionPiece() {
        let state = GameState()
        // Ordinary destination indices (0...90) carry no promotion.
        for index in UInt8(0)...UInt8(90) {
            XCTAssertNil(state.getPromotionPiece(for: index), "index \(index) should not decode as a promotion")
        }
    }

    // MARK: - Whole-game round trips

    /// The core characterization: the app has two independent move-application paths —
    /// `makeMove`/`unmakeMove` (used by the CPU search, maintains derived state incrementally) and
    /// `movePiece` (used by the decoder, maintains nothing). Replaying the same recorded game
    /// through each must land on the same board.
    ///
    /// Note the destination byte is ambiguous on its own: `destination + 91` for one square and
    /// `destination' + 92` for another can be the same number, so a promotion can only be decoded
    /// by asking `getPromotionPiece` which piece that byte means. Both paths therefore decode
    /// identically here, and what is under test is the two *applications* agreeing.
    func testTheTwoMoveApplicationPathsAgreeWhenReplayingARecordedGame() {
        let games = SelfPlayCorpus.prefix(3)
        XCTAssertEqual(games.count, 3)

        for (gameNumber, game) in games.enumerated() {
            var played = GameState()

            for (ply, pair) in stride(from: 1, to: game.hexPgn.count - 1, by: 2).enumerated() {
                // The decoder derives the mover from the ply index rather than the board.
                played.currentPlayer = ply.isMultiple(of: 2) ? .white : .black

                let rawDestination = game.hexPgn[pair + 1]
                var promotionType: PieceType = .queen
                var decodedPromotion: PieceType?
                var adjustment = 0

                if rawDestination >= 91 {
                    let lookup = Int(rawDestination) + (played.currentPlayer == .white ? 1 : 0)
                    let piece = played.getPromotionPiece(for: UInt8(clamping: lookup))
                    decodedPromotion = piece?.type
                    promotionType = piece?.type ?? .queen
                    adjustment = Int(Self.promotionOffsets.first { $0.type == piece?.type }?.offset ?? 0)
                }

                // Int arithmetic on purpose. This was `rawDestination - adjustment` on UInt8,
                // which *traps* on underflow and takes the whole test host down — the run
                // reports "Restarting after unexpected exit, crash, or test timeout" and 163 of
                // 164 tests, with no indication of which one or why. A promotion byte whose
                // decode disagrees with what the encoder wrote is exactly the interesting case,
                // so it has to be a readable failure, and it has to print the game: these are
                // randomly generated, so without the bytes a failure is not reproducible.
                let destinationIndex = Int(rawDestination) - adjustment
                guard (0..<GameState.tileCount).contains(destinationIndex) else {
                    XCTFail("""
                        game \(gameNumber), ply \(ply), mover \(played.currentPlayer.rawValue): \
                        destination byte \(rawDestination) decoded as promotion \
                        \(decodedPromotion?.rawValue ?? "none") (offset \(adjustment)), giving \
                        tile index \(destinationIndex), which is off the 91-tile board.
                        HexPgn: \(game.hexPgn)
                        """)
                    return
                }

                guard let from = Square(algebraic: played.positionIntToString(index: game.hexPgn[pair])),
                      let to = Square(algebraic: played.positionIntToString(index: UInt8(destinationIndex)))
                else {
                    XCTFail("game \(gameNumber), ply \(ply): unparseable square. HexPgn: \(game.hexPgn)")
                    return
                }
                _ = played.makeMove(from: from, to: to, promotionType: promotionType)
            }

            // Decode path: rebuild from the bytes alone, via movePiece.
            var decoded = GameState()
            decoded = decoded.HexPgnToGameState(pgn: game.hexPgn)

            XCTAssertEqual(
                boardDescription(of: decoded), boardDescription(of: played),
                "game \(gameNumber): makeMove and movePiece disagree on the final board"
            )
            XCTAssertEqual(decoded.whiteKingPosition, played.whiteKingPosition, "game \(gameNumber)")
            XCTAssertEqual(decoded.blackKingPosition, played.blackKingPosition, "game \(gameNumber)")
        }
    }

    func testDecodingPreservesTheRecordedBytesExactly() {
        let game = SelfPlayCorpus.first
        var state = GameState()
        state = state.HexPgnToGameState(pgn: game.hexPgn)
        XCTAssertEqual(state.HexPgn, game.hexPgn, "decoding should keep the move bytes verbatim")
        XCTAssertEqual(state.turnCount, (game.hexPgn.count - 1) / 2)
    }

    func testDecodingAnEmptyOrVariantOnlyGameLeavesTheOpeningPosition() {
        let opening = boardDescription(of: GameState())

        var fromEmpty = GameState()
        fromEmpty = fromEmpty.HexPgnToGameState(pgn: [])
        XCTAssertEqual(boardDescription(of: fromEmpty), opening)

        var fromVariantByteOnly = GameState()
        fromVariantByteOnly = fromVariantByteOnly.HexPgnToGameState(pgn: [0])
        XCTAssertEqual(boardDescription(of: fromVariantByteOnly), opening)
        XCTAssertEqual(fromVariantByteOnly.currentPlayer, .white)
        XCTAssertEqual(fromVariantByteOnly.turnCount, 0)
    }

    // MARK: - Resume loses progress state (pinning current behavior)

    /// `HexPgnToGameState` replays moves through `movePiece`, which maintains none of the
    /// progress counters. Resuming a saved game therefore starts over on the draw clocks and on
    /// the achievement progress that depends on them. Pinned here as current behavior, not
    /// endorsed — this is one of the things the refactor should fix.
    func testResumingAGameResetsDrawClocksAndProgressCounters() {
        let game = SelfPlayCorpus.first
        var resumed = GameState()
        resumed = resumed.HexPgnToGameState(pgn: game.hexPgn)

        XCTAssertEqual(resumed.halfmoveClock, 0, "resume currently restarts the 50-move clock")
        XCTAssertTrue(resumed.positionHistory.isEmpty, "resume currently loses repetition history")
        XCTAssertTrue(resumed.visitedTileIndices.isEmpty, "resume currently loses Hexplorer progress")
        XCTAssertEqual(resumed.promotionCount(for: .white), 0)
        XCTAssertEqual(resumed.promotionCount(for: .black), 0)
    }

    /// Derived state is likewise not maintained by the decode path: `movePiece` writes through the
    /// board subscript, which updates nothing, so a resumed game carries the *opening position's*
    /// Zobrist hash until someone calls `refreshDerivedState`. `GameScene` does call it, so this
    /// is latent rather than live — but it means any new caller of the decoder inherits the bug.
    func testResumedGameCarriesStaleDerivedStateUntilRefreshed() {
        let game = SelfPlayCorpus.first
        XCTAssertGreaterThan(game.hexPgn.count, 1, "need at least one move for the board to have changed")

        var resumed = GameState()
        resumed = resumed.HexPgnToGameState(pgn: game.hexPgn)

        var refreshed = resumed
        refreshed.refreshDerivedState()

        XCTAssertNotEqual(
            resumed.zobristHash, refreshed.zobristHash,
            "the decode path should be leaving a stale hash; if this now passes, the decoder "
            + "started maintaining derived state and this test should assert equality instead"
        )
        XCTAssertEqual(
            resumed.zobristHash, GameState().zobristHash,
            "the stale hash should still be the opening position's"
        )
    }

    // MARK: - Notation history

    func testNotationHistoryHasOneEntryPerRecordedMove() {
        let game = SelfPlayCorpus.first
        var state = GameState()
        state = state.HexPgnToGameState(pgn: game.hexPgn)

        let notation = state.moveNotationHistory()
        XCTAssertEqual(notation.count, (game.hexPgn.count - 1) / 2, "one notation entry per half-move")
        XCTAssertFalse(notation.contains(""), "no empty notation entries")
    }

    func testNotationHistoryIsEmptyForAFreshGame() {
        XCTAssertTrue(GameState().moveNotationHistory().isEmpty)
    }
}
