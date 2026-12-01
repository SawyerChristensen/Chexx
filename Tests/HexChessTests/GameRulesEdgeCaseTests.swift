import XCTest
import HexChessKit
@testable import HexChess

/// Edge-case behavior tests for the CPU-facing move rules: en passant capture, promotion-choice
/// handling, and pinned-piece move filtering. Glinski's hexagonal chess (this app's only variant)
/// has no castling (see TutorialSheet's rules text), so that case is intentionally not covered here.
final class GameRulesEdgeCaseTests: XCTestCase {
    // Board with no pieces at all and both slider counts zeroed, so tests can place only the
    // pieces a given position needs without stale counts/material from GameState()'s default setup.
    private func emptyGameState(currentPlayer: PieceColor) -> GameState {
        var state = GameState()
        state.board = Array(repeating: nil, count: GameState.tileCount)
        state.whiteSliderCount = 0
        state.blackSliderCount = 0
        state.currentPlayer = currentPlayer
        return state
    }

    // MARK: - En passant

    // White double-steps f4-f6, flagging the pawn as an en passant target. Black's e5 pawn is
    // diagonally adjacent to that target and should be able to capture en passant by moving to f5,
    // removing the f6 pawn even though f5 itself was empty.
    func testEnPassantCaptureRemovesTheDoubleSteppedPawn() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .pawn), at: "f4") // (5,3)
        state.setPiece(Piece(color: .black, type: .pawn, hasMoved: true), at: "e5") // (4,4)

        _ = state.makeMove(from: Square(col: 5, row: 3), to: Square(col: 5, row: 5)) // f4-f6 double step
        XCTAssertEqual(state[5, 5]?.isEnPassantTarget, true)

        let blackMoves = Set(MoveGenerator.pawnMoves(.black, at: Square(col: 4, row: 4), in: state).map(\.algebraic))
        XCTAssertTrue(blackMoves.contains("f5"), "black e5 pawn should be able to capture en passant onto f5")

        _ = state.makeMove(from: Square(col: 4, row: 4), to: Square(col: 5, row: 4)) // e5xf5 en passant

        XCTAssertNil(state[5, 5], "the double-stepped white pawn should be removed by the en passant capture")
        XCTAssertEqual(state[5, 4]?.color, PieceColor.black)
        XCTAssertEqual(state[5, 4]?.type, PieceType.pawn)
    }

    // A single-step pawn move never sets the en passant flag, so a pawn that could otherwise be
    // captured en passant one tile over must NOT offer that capture.
    func testNoEnPassantCaptureAvailableAfterSingleStep() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .pawn), at: "f5") // (5,4)
        state.setPiece(Piece(color: .black, type: .pawn, hasMoved: true), at: "e5") // (4,4)

        _ = state.makeMove(from: Square(col: 5, row: 4), to: Square(col: 5, row: 5)) // f5-f6 single step
        XCTAssertEqual(state[5, 5]?.isEnPassantTarget, false)

        let blackMoves = Set(MoveGenerator.pawnMoves(.black, at: Square(col: 4, row: 4), in: state).map(\.algebraic))
        XCTAssertFalse(blackMoves.contains("f5"), "no en passant capture should exist after a single-step pawn move")
    }

    // MARK: - Promotion choices

    // makeMove's promotionType parameter should be honored exactly, so the CPU's choice of
    // underpromotion (e.g. to a knight) actually lands rather than always becoming a queen.
    func testPawnPromotionRespectsRequestedPieceType() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .pawn, hasMoved: true), at: "f10") // (5,9)

        _ = state.makeMove(from: Square(col: 5, row: 9), to: Square(col: 5, row: 10), promotionType: .knight)

        XCTAssertEqual(state[5, 10]?.type, PieceType.knight)
        XCTAssertEqual(state[5, 10]?.color, PieceColor.white)
    }

    // Omitting promotionType should still default to queen, matching makeMove's default parameter.
    func testPawnPromotionDefaultsToQueenWhenUnspecified() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .pawn, hasMoved: true), at: "f10") // (5,9)

        _ = state.makeMove(from: Square(col: 5, row: 9), to: Square(col: 5, row: 10))

        XCTAssertEqual(state[5, 10]?.type, PieceType.queen)
    }

    // Regression guard for the "gameCPU will not see knight's moves upon promotion, only queen"
    // bug: once a pawn underpromotes to a knight, its legal moves must follow knight movement
    // (short jumps), not carry over queen-style sliding moves.
    func testPromotedKnightMovesLikeAKnightNotAQueen() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .pawn, hasMoved: true), at: "f10") // (5,9)

        _ = state.makeMove(from: Square(col: 5, row: 9), to: Square(col: 5, row: 10), promotionType: .knight)

        let expectedKnightMoves = Set(MoveGenerator.knightMoves(.white, at: Square(col: 5, row: 10), in: state).map(\.algebraic))
        let actualMoves = Set(MoveGenerator.validMoves(for: .white, type: .knight, at: Square(col: 5, row: 10), in: &state).map(\.algebraic))

        XCTAssertFalse(expectedKnightMoves.isEmpty)
        XCTAssertEqual(actualMoves, expectedKnightMoves)
    }

    // MARK: - Pinned-piece move filtering

    // A white knight at a3, directly between the white king at a1 and a black rook at a5 on the
    // same file, is pinned: removing it would expose the king to the rook's ray. Since a knight
    // can't move without leaving that file, every one of its pseudo-legal moves must be filtered out.
    func testPinnedKnightHasNoLegalMoves() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .knight), at: "a3") // (0,2)
        state.setPiece(Piece(color: .black, type: .rook), at: "a5") // (0,4)
        state.blackSliderCount = 1

        let pseudoLegalMoves = MoveGenerator.knightMoves(.white, at: Square(col: 0, row: 2), in: state)
        XCTAssertFalse(pseudoLegalMoves.isEmpty, "sanity check: the knight should have pseudo-legal moves before pin filtering")

        let legalMoves = MoveGenerator.validMoves(for: .white, type: .knight, at: Square(col: 0, row: 2), in: &state)
        XCTAssertTrue(legalMoves.isEmpty, "a pinned knight has no legal moves since it can't stay on the pin line")
    }

    // A white rook pinned along its own file (same setup as above, but the pinned piece is itself
    // a rook) can still legally move as long as it stays on the pin line, including capturing the
    // pinning rook outright, since none of those moves expose the king.
    func testPinnedRookCanStillMoveAlongThePinLine() {
        var state = emptyGameState(currentPlayer: .white)
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        state.setPiece(Piece(color: .white, type: .rook), at: "a3") // (0,2)
        state.setPiece(Piece(color: .black, type: .rook), at: "a5") // (0,4)
        state.whiteSliderCount = 1
        state.blackSliderCount = 1

        let legalMoves = Set(MoveGenerator.validMoves(for: .white, type: .rook, at: Square(col: 0, row: 2), in: &state).map(\.algebraic))

        // a2 (staying between king and pin), a4 (still blocking), a5 (capturing the pinning rook)
        XCTAssertEqual(legalMoves, ["a2", "a4", "a5"])
    }

    // MARK: - Opening book

    // GameCPU short-circuits its very first move (Black's reply to White's first move) with a
    // hardcoded mirrored pawn push instead of running a search, whenever White's opening move was
    // itself a single or double pawn push. See GameCPU.openingBookMove.
    func testOpeningBookMirrorsASingleStepPawnPush() {
        var state = GameState()
        _ = state.makeMove(from: Square(col: 9, row: 0), to: Square(col: 9, row: 1)) // k1-k2
        state.addMoveToHexPgn(from: "k1", to: "k2", promotionOffset: 0)
        state.currentPlayer = .black
        XCTAssertEqual(state.HexPgn.count, 3, "sanity check: exactly White's first move has been recorded")

        let cpu = GameCPU(difficulty: .extraHard)
        let move = cpu.findMove(gameState: &state)
        XCTAssertEqual(move?.from, "k7")
        XCTAssertEqual(move?.to, "k6")
    }

    func testOpeningBookMirrorsADoubleStepPawnPush() {
        var state = GameState()
        _ = state.makeMove(from: Square(col: 9, row: 0), to: Square(col: 9, row: 2)) // k1-k3
        state.addMoveToHexPgn(from: "k1", to: "k3", promotionOffset: 0)
        state.currentPlayer = .black
        XCTAssertEqual(state.HexPgn.count, 3, "sanity check: exactly White's first move has been recorded")

        let cpu = GameCPU(difficulty: .extraHard)
        let move = cpu.findMove(gameState: &state)
        XCTAssertEqual(move?.from, "k7")
        XCTAssertEqual(move?.to, "k5")
    }

    func testOpeningBookOpensWithACentralPawnPushWhenCPUPlaysWhite() {
        let legalOpenings: Set<String> = ["e4-e5", "e4-e6", "f5-f6", "f5-f7", "g4-g5", "g4-g6"]
        for _ in 0..<20 {
            var state = GameState()
            XCTAssertEqual(state.HexPgn.count, 1, "sanity check: no moves recorded yet")

            let cpu = GameCPU(difficulty: .extraHard)
            guard let move = cpu.findMove(gameState: &state) else { return XCTFail("expected a book move") }
            XCTAssertTrue(legalOpenings.contains("\(move.from)-\(move.to)"), "unexpected opening \(move.from)-\(move.to)")
        }
    }

    // MARK: - Move notation

    // A plain single-square pawn push has no piece letter and no capture mark.
    func testMoveNotationForAPlainPawnPush() {
        var state = GameState()
        state.HexPgn = [0, state.positionStringToInt(position: "f5"), state.positionStringToInt(position: "f6")]

        XCTAssertEqual(state.moveNotationHistory(), ["f6"])
    }

    // A piece move gets its letter and, when landing on an occupied square, an "x" — using a
    // teleport-style move (moveNotationHistory/movePiece don't validate legality, same as
    // HexPgnToGameState) so the test isn't tangled up with real rook geometry.
    func testMoveNotationForAPieceCapture() {
        var state = GameState()
        state.HexPgn = [0, state.positionStringToInt(position: "c1"), state.positionStringToInt(position: "i7")]

        XCTAssertEqual(state.moveNotationHistory(), ["Rxi7"], "c1 is a white rook, i7 holds a black pawn in the opening position")
    }

    // Promotion is encoded as the destination board index plus a fixed per-piece offset (91 for
    // queen here) — see GameState.HexPgnToGameState's decode loop, which this mirrors.
    func testMoveNotationForAPromotion() {
        // f is the tallest file (11 rows), so its far edge — where a white pawn actually promotes
        // — is f11, not some arbitrary square: the +91/+92 promotion-offset scheme only round-trips
        // through GameState.getPromotionPiece's hardcoded per-file index arrays for the real
        // promotion-rank square of each file. Uses a minimal custom board (not the real opening
        // position, which already has a black bishop sitting on f11) so the promotion lands on an
        // empty square instead of incidentally also being a capture.
        var probe = emptyGameState(currentPlayer: .white)
        let queenReachFromF11 = Set(MoveGenerator.validMoves(for: .white, type: .queen, at: "f11", in: &probe))
        // Pick a king square the promoted queen provably doesn't attack, via real move generation
        // rather than hand-deriving hex queen geometry, so this test doesn't also incidentally
        // exercise the "+" check suffix.
        let safeKingSquare = try! XCTUnwrap(["a1", "a2", "a3", "a4"].first { !queenReachFromF11.contains($0) })

        var custom = emptyGameState(currentPlayer: .white)
        custom.whiteKingPosition = safeKingSquare
        custom.blackKingPosition = safeKingSquare
        custom.setPiece(Piece(color: .white, type: .pawn), at: "f5")

        var state = GameState()
        let promoteToQueenOffset: UInt8 = 91
        state.HexPgn = [0, state.positionStringToInt(position: "f5"), state.positionStringToInt(position: "f11") + promoteToQueenOffset]

        XCTAssertEqual(state.moveNotationHistory(from: custom), ["f11=Q"])
    }

    // A move that exposes the opposing king gets a "+" suffix. The checking square is derived from
    // real knight move generation (same trick AchievementConditionTests.
    // testCheckingPieceIdentifiesTheKnightGivingCheck uses) instead of hand-deriving hex knight
    // offsets, then reused in reverse: a knight's move-to set from the king's square is exactly the
    // set of squares a knight could check that king from.
    func testMoveNotationAppendsPlusWhenTheMoveExposesTheOpposingKing() {
        var probe = emptyGameState(currentPlayer: .white)
        probe.setPiece(Piece(color: .black, type: .king), at: "f6")
        probe.blackKingPosition = "f6"
        let checkSquare = try! XCTUnwrap(MoveGenerator.validMoves(for: .black, type: .knight, at: "f6", in: &probe).first)

        var custom = emptyGameState(currentPlayer: .white)
        custom.setPiece(Piece(color: .white, type: .king), at: "a1")
        custom.whiteKingPosition = "a1"
        custom.setPiece(Piece(color: .black, type: .king), at: "f6")
        custom.blackKingPosition = "f6"
        let origin: Square = checkSquare == "b1" ? "c1" : "b1"
        custom.setPiece(Piece(color: .white, type: .knight), at: origin)

        var state = GameState()
        state.HexPgn = [0, UInt8(origin.boardIndex), UInt8(checkSquare.boardIndex)]

        let notations = state.moveNotationHistory(from: custom)

        XCTAssertEqual(notations.count, 1)
        XCTAssertTrue(notations.first?.hasSuffix("+") == true, "expected a check suffix, got \(notations.first ?? "<nil>")")
    }
}
