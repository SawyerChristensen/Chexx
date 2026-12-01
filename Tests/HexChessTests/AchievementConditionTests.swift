import XCTest
import HexChessKit
@testable import HexChess

/// Covers the board-derived conditions behind the Group A achievements (Tactical Hexcellence,
/// Hexclusion Zone). The unlock calls themselves live inside GameScene's game-over handler and
/// aren't reachable from a unit test, so what's pinned here is the logic those calls rely on:
/// the starting-piece-count constant, and the two facts that make the smothered-mate test valid.
final class AchievementConditionTests: XCTestCase {

    // Same empty-board helper the other suites use: no pieces, zeroed slider counts, so a test
    // places only what its position needs.
    private func emptyGameState(currentPlayer: PieceColor) -> GameState {
        var state = GameState()
        state.board = Array(repeating: nil, count: GameState.tileCount)
        state.whiteSliderCount = 0
        state.blackSliderCount = 0
        state.currentPlayer = currentPlayer
        return state
    }

    // MARK: - Tactical Hexcellence

    // startingPieceCountPerSide is hand-maintained next to setInitialPiecePositions, and Tactical
    // Hexcellence ("checkmate without losing any pieces") compares the winner's surviving piece
    // count against it. If someone edits the opening setup without updating the constant, the
    // achievement silently stops being winnable — this test is what catches that.
    func testStartingPieceCountConstantMatchesTheInitialBoard() {
        let state = GameState()
        let white = state.getPieces(for: .white).count
        let black = state.getPieces(for: .black).count

        XCTAssertEqual(white, GameState.startingPieceCountPerSide)
        XCTAssertEqual(black, GameState.startingPieceCountPerSide)
    }

    // MARK: - Hexclusion Zone (smothered mate)

    // The smothered-mate test is `loserKingWouldBeValidMoves.isEmpty`, which is only a valid
    // stand-in for "every neighbour is a friendly piece" because king move generation drops
    // own-colour squares. Pin that: a king boxed in by its own pieces has nowhere to go.
    func testKingSurroundedByFriendlyPiecesHasNoPseudoLegalMoves() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        // a1's five on-board neighbours, per testKingInCornerHasFiveMoves.
        for square: Square in ["a2", "b1", "b2", "b3", "c2"] {
            state.setPiece(Piece(color: .white, type: .pawn), at: square)
        }

        let moves = MoveGenerator.validMoves(for: .white, type: .king, at: "a1", in: &state, skipKingCheck: true)

        XCTAssertTrue(moves.isEmpty, "a king walled in by its own pieces should have no destinations")
    }

    // The other half of that assumption: an *enemy* piece on a neighbouring tile is capturable, so
    // it still counts as a destination. This is what keeps the achievement from firing on a king
    // that's merely surrounded — it has to be surrounded by its *own* pieces.
    func testKingWithAnAdjacentEnemyPieceStillHasAMove() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        for square: Square in ["a2", "b1", "b2", "b3"] {
            state.setPiece(Piece(color: .white, type: .pawn), at: square)
        }
        state.setPiece(Piece(color: .black, type: .pawn), at: "c2")

        let moves = MoveGenerator.validMoves(for: .white, type: .king, at: "a1", in: &state, skipKingCheck: true)

        XCTAssertEqual(moves, ["c2"], "the one enemy-held neighbour should remain available as a capture")
    }

    // MoveGenerator.checkingPiece(against:in:) is the new hook Hexclusion Zone uses to require that the mate was
    // delivered by a knight. Placing the knight on a square it could itself move to from the king's
    // tile keeps this independent of Glinski's knight geometry.
    func testCheckingPieceIdentifiesTheKnightGivingCheck() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "f6")
        state.whiteKingPosition = "f6"

        let knightAttackSquares = MoveGenerator.validMoves(for: .white, type: .knight, at: "f6", in: &state)
        let attackSquare = try! XCTUnwrap(knightAttackSquares.first)
        state.setPiece(Piece(color: .black, type: .knight), at: attackSquare)

        let checker = MoveGenerator.checkingPiece(against: .white, in: state)

        XCTAssertEqual(checker?.type, PieceType.knight)
        XCTAssertEqual(checker?.color, PieceColor.black)
    }

    // A queen check must not satisfy the knight requirement — otherwise any mate with the king
    // boxed in by its own pieces would count as smothered.
    func testCheckingPieceReportsANonKnightCheckerAsItself() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "f6")
        state.whiteKingPosition = "f6"
        state.setPiece(Piece(color: .black, type: .queen), at: "f7")
        state.blackSliderCount = 1

        let checker = MoveGenerator.checkingPiece(against: .white, in: state)

        XCTAssertEqual(checker?.type, PieceType.queen)
        XCTAssertNotEqual(checker?.type, PieceType.knight)
    }

    func testCheckingPieceIsNilWhenTheKingIsNotInCheck() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "f6")
        state.whiteKingPosition = "f6"
        state.setPiece(Piece(color: .black, type: .king), at: "a1")
        state.blackKingPosition = "a1"

        XCTAssertNil(MoveGenerator.checkingPiece(against: .white, in: state))
    }

    // MARK: - Group B per-game counters

    // The migration hazard: GameState has a hand-written init(from:), and these counters were added
    // after games were already being saved to disk. A save written before they existed must still
    // load, with the counters defaulting rather than throwing.
    func testGameStateDecodesSavesWrittenBeforeTheAchievementCountersExisted() throws {
        let encoded = try JSONEncoder().encode(GameState())
        var json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        for key in ["whitePromotionCount", "blackPromotionCount", "whiteTimesPutInCheck",
                    "blackTimesPutInCheck", "visitedTileIndices"] {
            XCTAssertNotNil(json[key], "\(key) should be persisted, otherwise it can't survive a reload")
            json.removeValue(forKey: key)
        }

        let legacy = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(GameState.self, from: legacy)

        XCTAssertEqual(decoded.whitePromotionCount, 0)
        XCTAssertEqual(decoded.blackPromotionCount, 0)
        XCTAssertEqual(decoded.whiteTimesPutInCheck, 0)
        XCTAssertEqual(decoded.blackTimesPutInCheck, 0)
        XCTAssertTrue(decoded.visitedTileIndices.isEmpty)
    }

    // The counters are the one bit of per-game state that can't be recomputed from the board, so
    // unlike material/zobrist they genuinely have to round-trip.
    func testAchievementCountersSurviveASaveAndReload() throws {
        var state = GameState()
        state.recordPromotion(for: .white)
        state.recordPromotion(for: .white)
        state.recordPutInCheck(.black)
        state.visitedTileIndices.insert(GameState.boardIndex(col: 3, row: 2))

        let decoded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(state))

        XCTAssertEqual(decoded.whitePromotionCount, 2)
        XCTAssertEqual(decoded.blackPromotionCount, 0)
        XCTAssertEqual(decoded.blackTimesPutInCheck, 1)
        XCTAssertEqual(decoded.whiteTimesPutInCheck, 0)
        XCTAssertEqual(decoded.visitedTileIndices, [GameState.boardIndex(col: 3, row: 2)])
    }

    func testPerColourCountersDoNotLeakIntoEachOther() {
        var state = GameState()
        state.recordPromotion(for: .black)
        state.recordPutInCheck(.white)

        XCTAssertEqual(state.promotionCount(for: .black), 1)
        XCTAssertEqual(state.promotionCount(for: .white), 0)
        XCTAssertEqual(state.timesPutInCheck(.white), 1)
        XCTAssertEqual(state.timesPutInCheck(.black), 0)
    }

    // turnCount backs Hexhausted and is derived from HexPgn's layout (one variant byte, then two
    // bytes per move) rather than a stored counter — so it's worth pinning that arithmetic.
    func testTurnCountDerivesFromTheHexPgnMoveList() {
        var state = GameState()
        XCTAssertEqual(state.turnCount, 0, "a fresh game has only the variant byte")

        state.HexPgn.append(contentsOf: [10, 20])
        XCTAssertEqual(state.turnCount, 1)

        state.HexPgn.append(contentsOf: [30, 40])
        XCTAssertEqual(state.turnCount, 2)
    }

    // MARK: - Localization

    // Achievement.title/description are NSLocalizedString lookups on "ach_<id>_title" /
    // "ach_<id>_description", and NSLocalizedString returns the key itself when the string is
    // missing — so a forgotten catalog entry shows up in the UI as a raw "ach_hexathon_title".
    // This is the guard: every registered achievement must resolve to real text.
    func testEveryRegisteredAchievementHasLocalizedTitleAndDescription() {
        let ids = [
            "hexceptional_win", "hex_machina", "hextra_power", "hexceeded_hexpectations",
            "friendly_hexchange", "hexcalibur", "hexecutioner", "hexpedition", "hextreme_measures",
            "tactical_hexcellence", "hexclusion_zone", "un_hexciting_finish", "hexceptional_morale",
            "great_hexcape", "hexplorer", "hexpect_the_unexpected", "hexhausted", "hexathon",
            "hexperimenter", "seasoned_hexpert",
        ]

        for id in ids {
            let achievement = Achievement(id: id, isUnlocked: false)
            XCTAssertNotEqual(achievement.title, "ach_\(id)_title",
                              "missing Localizable.xcstrings entry for ach_\(id)_title")
            XCTAssertNotEqual(achievement.description, "ach_\(id)_description",
                              "missing Localizable.xcstrings entry for ach_\(id)_description")
            XCTAssertFalse(achievement.title.isEmpty)
            XCTAssertFalse(achievement.description.isEmpty)
        }
    }

    // MARK: - Group C cross-game progress

    // openingKey backs Hexperimenter ("win with 10 different openings"), so two different first
    // moves must produce two different keys, and the same move must produce the same key.
    func testOpeningKeyDistinguishesDifferentFirstMoves() {
        var a = GameState()
        a.HexPgn.append(contentsOf: [10, 20])

        var b = GameState()
        b.HexPgn.append(contentsOf: [11, 21])

        var sameAsA = GameState()
        sameAsA.HexPgn.append(contentsOf: [10, 20])

        XCTAssertNotNil(a.openingKey(for: .white))
        XCTAssertNotEqual(a.openingKey(for: .white), b.openingKey(for: .white))
        XCTAssertEqual(a.openingKey(for: .white), sameAsA.openingKey(for: .white))
    }

    // White's opening sits at HexPgn[1...2] and Black's at [3...4], so Black has no key until it
    // has actually moved — otherwise every Black win would record the same nil-ish opening.
    func testOpeningKeyIsNilUntilThatColourHasMoved() {
        var state = GameState()
        XCTAssertNil(state.openingKey(for: .white), "no moves yet")
        XCTAssertNil(state.openingKey(for: .black))

        state.HexPgn.append(contentsOf: [10, 20])
        XCTAssertNotNil(state.openingKey(for: .white))
        XCTAssertNil(state.openingKey(for: .black), "Black still hasn't moved")

        state.HexPgn.append(contentsOf: [30, 40])
        XCTAssertNotNil(state.openingKey(for: .black))
    }

    // The two colours read different byte pairs; a bug swapping the offsets would make both
    // players' openings identical and quietly cap Hexperimenter's progress.
    func testOpeningKeysForBothColoursAreReadFromDifferentMoves() {
        var state = GameState()
        state.HexPgn.append(contentsOf: [10, 20])
        state.HexPgn.append(contentsOf: [30, 40])

        XCTAssertNotEqual(state.openingKey(for: .white), state.openingKey(for: .black))
    }

    // Hexplorer compares visited tiles against the full board, so the two must agree on size.
    func testVisitingEveryTileMatchesTheBoardSize() {
        var state = GameState()
        for index in 0..<GameState.tileCount {
            state.visitedTileIndices.insert(index)
        }

        XCTAssertEqual(state.visitedTileIndices.count, GameState.tileCount)
        XCTAssertEqual(GameState.tileCount, 91, "Glinski's board is 91 hexes")
    }
}
