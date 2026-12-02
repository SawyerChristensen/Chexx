import XCTest
import HexChessKit
@testable import HexChess

/// Phase 3 of REFACTOR_PLAN.md moved what a move does to the position out of
/// `GameScene.finalizeMove` — 535 lines inside an `SKScene`, which is why none of this had tests
/// — and into `GameSession`. These are the tests that became possible.
@MainActor
final class GameSessionTests: XCTestCase {

    private func emptySession(currentPlayer: PieceColor) -> GameSession {
        var state = GameState()
        state.board = Array(repeating: nil, count: GameState.tileCount)
        state.whiteSliderCount = 0
        state.blackSliderCount = 0
        state.currentPlayer = currentPlayer
        // Kings far apart and out of the way, so positions below are about the piece under test.
        state.setPiece(Piece(color: .white, type: .king), at: "a1")
        state.whiteKingPosition = "a1"
        state.setPiece(Piece(color: .black, type: .king), at: "l1")
        state.blackKingPosition = "l1"
        return GameSession(state: state)
    }

    private func moveContext(from events: [SessionEvent]) -> MoveContext? {
        for event in events {
            if case .moved(let context) = event { return context }
        }
        return nil
    }

    private func outcome(from events: [SessionEvent]) -> GameOutcome? {
        for event in events {
            if case .ended(let outcome) = event { return outcome }
        }
        return nil
    }

    // MARK: - Applying a move

    func testApplyingAMoveMovesThePieceAndFlipsTheSideToMove() throws {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .rook), at: "f1")

        let events = session.apply(Move(from: "f1", to: "f4"))

        XCTAssertNil(session.state["f1"])
        XCTAssertEqual(session.state["f4"]?.type, PieceType.rook)
        XCTAssertEqual(session.state.currentPlayer, .black, "the side to move flips as part of applying a move")

        let context = try XCTUnwrap(moveContext(from: events))
        XCTAssertEqual(context.move, Move(from: "f1", to: "f4"))
        XCTAssertFalse(context.wasCapture)
        XCTAssertFalse(context.wasPromotion)
    }

    func testApplyingAMoveReportsACapture() throws {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .rook), at: "f1")
        session.state.setPiece(Piece(color: .black, type: .pawn), at: "f4")

        let events = session.apply(Move(from: "f1", to: "f4"))

        let context = try XCTUnwrap(moveContext(from: events))
        XCTAssertTrue(context.wasCapture, "the capture has to be read before the destination is overwritten")
    }

    func testEveryMoveIsRecordedInHexPgnAndMarksTheTileVisited() {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .rook), at: "f1")
        let before = session.state.HexPgn.count

        session.apply(Move(from: "f1", to: "f4"))

        XCTAssertEqual(session.state.HexPgn.count, before + 2, "a move is two HexPgn bytes")
        XCTAssertTrue(session.state.visitedTileIndices.contains(Square("f4").boardIndex))
    }

    func testTheMoversFirstMoveIsReportedAsSuch() throws {
        let session = GameSession()   // real opening position, White to move, HexPgn == [variant]

        let whiteFirst = try XCTUnwrap(moveContext(from: session.apply(Move(from: "f5", to: "f6"))))
        XCTAssertTrue(whiteFirst.wasMoversFirstMove)

        let blackFirst = try XCTUnwrap(moveContext(from: session.apply(Move(from: "f7", to: "f6"))))
        XCTAssertTrue(blackFirst.wasMoversFirstMove, "Black's first move is at HexPgn count 3")

        let whiteSecond = try XCTUnwrap(moveContext(from: session.apply(Move(from: "e4", to: "e5"))))
        XCTAssertFalse(whiteSecond.wasMoversFirstMove)
    }

    // MARK: - Promotion

    func testPromotingReplacesThePawnAndRecordsIt() throws {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .pawn, hasMoved: true), at: "f10")

        let events = session.apply(Move(from: "f10", to: "f11", promotion: .knight), promoteTo: .knight)

        XCTAssertEqual(session.state["f11"]?.type, PieceType.knight)
        XCTAssertEqual(session.state.promotionCount(for: .white), 1)

        let context = try XCTUnwrap(moveContext(from: events))
        XCTAssertTrue(context.wasPromotion)
        XCTAssertEqual(context.piece.type, PieceType.knight, "the context carries the piece as it landed, already promoted")
    }

    // MARK: - En passant

    func testADoubleStepLeavesThePawnOpenToEnPassant() throws {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .pawn), at: "f4")

        let events = session.apply(Move(from: "f4", to: "f6"))

        XCTAssertEqual(session.state["f6"]?.isEnPassantTarget, true)
        XCTAssertEqual(session.state.enPassantSquare, Square("f6"))
        XCTAssertEqual(try XCTUnwrap(moveContext(from: events)).enPassantTarget, Square("f6"))
    }

    /// The engine takes the en passant pawn itself now. It used to happen in
    /// `GameScene.updateGameState`, inside an `if let capturedPieceNode = findPieceNode(...)`, so
    /// clearing the board depended on finding a sprite — and the scene's condition didn't require
    /// the capturing pawn to have moved diagonally onto an empty square, which
    /// `GameState.makeMove` (the path the CPU search sees) always did.
    func testCapturingEnPassantRemovesThePawnAndReportsItsSquare() throws {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .pawn), at: "f4")
        session.state.setPiece(Piece(color: .black, type: .pawn, hasMoved: true), at: "e5")

        session.apply(Move(from: "f4", to: "f6"))               // White double-steps past e5
        let events = session.apply(Move(from: "e5", to: "f5"))  // Black takes en passant

        XCTAssertNil(session.state["f6"], "the double-stepped pawn is taken")
        XCTAssertEqual(session.state["f5"]?.color, PieceColor.black)

        let context = try XCTUnwrap(moveContext(from: events))
        XCTAssertEqual(context.enPassantCapture, Square("f6"),
                       "the engine reports which square it emptied, so the scene knows which sprite to remove")
    }

    func testAStraightDoubleStepDoesNotDisturbAnEnPassantTarget() {
        let session = emptySession(currentPlayer: .white)
        session.state.setPiece(Piece(color: .white, type: .pawn), at: "f4")
        session.state.setPiece(Piece(color: .black, type: .pawn, hasMoved: true), at: "e5")

        session.apply(Move(from: "f4", to: "f6"))
        // Black answers with an unrelated king move rather than the capture.
        session.apply(Move(from: "l1", to: "l2"))

        XCTAssertEqual(session.state["f6"]?.isEnPassantTarget, false,
                       "the window to capture has passed, so the flag is cleared")
    }

    // MARK: - Status reporting

    func testPuttingTheOpponentInCheckIsReportedAndTallied() throws {
        // Black king cornered on a1; a White rook stepping to b2 attacks it from next door. Same
        // geometry as HexChessTests' corner checkmate, minus the second rook that would seal it.
        let session = emptySession(currentPlayer: .white)
        session.state[Square("a1")] = nil
        session.state[Square("l1")] = nil
        session.state.setPiece(Piece(color: .black, type: .king), at: "a1")
        session.state.blackKingPosition = "a1"
        session.state.setPiece(Piece(color: .white, type: .king), at: "l1")
        session.state.whiteKingPosition = "l1"
        session.state.setPiece(Piece(color: .white, type: .rook), at: "c2")
        session.state.whiteSliderCount = 1

        let events = session.apply(Move(from: "c2", to: "b2"))

        XCTAssertEqual(session.status, .check(from: ["b2"]))
        XCTAssertTrue(events.contains { if case .check(let color, _) = $0 { return color == .black } else { return false } },
                      "the event names the side now in check")
        XCTAssertEqual(session.state.timesPutInCheck(.black), 1,
                       "being put in check is tallied for The Great Hexcape")
    }

    func testCheckmateEndsTheGameAndNamesTheWinner() throws {
        // The corner checkmate from HexChessTests: Black king on a1, White rooks on b2 and b5.
        let session = emptySession(currentPlayer: .white)
        session.state[Square("a1")] = nil
        session.state[Square("l1")] = nil
        session.state.setPiece(Piece(color: .black, type: .king), at: "a1")
        session.state.blackKingPosition = "a1"
        session.state.setPiece(Piece(color: .white, type: .king), at: "l1")
        session.state.whiteKingPosition = "l1"
        session.state.setPiece(Piece(color: .white, type: .rook), at: "b2")
        session.state.setPiece(Piece(color: .white, type: .rook), at: "b6")
        session.state.whiteSliderCount = 2

        let events = session.apply(Move(from: "b6", to: "b5"))

        XCTAssertEqual(session.status, .checkmate)
        XCTAssertEqual(outcome(from: events), .checkmate(winner: .white))
        XCTAssertEqual(session.state.gameStatus, "ended")
    }

    func testAnOngoingMoveReportsNothingBeyondTheMove() {
        let session = GameSession()
        let events = session.apply(Move(from: "f5", to: "f6"))

        XCTAssertEqual(events.count, 1, "a quiet move reports only itself")
        XCTAssertEqual(session.status, .ongoing)
    }

    // MARK: - Reading the position

    func testLegalMovesAtAnEmptySquareIsEmpty() {
        let session = GameSession()
        XCTAssertTrue(session.legalMoves(at: "f6").isEmpty, "f6 is empty in the opening position")
    }

    func testLegalMovesMatchesTheGenerator() {
        let session = GameSession()
        var state = session.state
        let expected = MoveGenerator.validMoves(for: .white, type: .pawn, at: "f5", in: &state)

        XCTAssertEqual(session.legalMoves(at: "f5"), expected)
    }

    func testMoveHistoryGrowsWithEachMove() {
        let session = GameSession()
        XCTAssertTrue(session.moveHistory.isEmpty)

        session.apply(Move(from: "f5", to: "f6"))
        XCTAssertEqual(session.moveHistory.count, 1)

        session.apply(Move(from: "f7", to: "f6"))
        XCTAssertEqual(session.moveHistory.count, 2)
    }
}
