import XCTest
import HexChessKit
import SpriteKit
@testable import HexChess

// Exercises GameScene's touchDown/touchUp interaction handlers with a live SKView-presented
// scene, the same way both iOS touches (touchesBegan/touchesEnded) and native macOS mouse
// events (mouseDown/mouseUp) route into them — see GameScene.touchesBegan/touchesEnded and
// GameScene.mouseDown/mouseUp, which both just forward to touchDown(atPoint:)/touchUp(atPoint:).
// Confirms tile selection, piece movement, and turn advancement work end-to-end through that
// shared interaction code path, standing in for manually playing a game on the native macOS
// destination (not otherwise verifiable in this environment without a live, unlocked screen).
// The scene now plays only online games, so each test plays one with no game on the server.
@MainActor
final class GameSceneInteractionTests: XCTestCase {
    override func tearDown() {
        MultiplayerManager.shared.currentPlayerColor = nil
        super.tearDown()
    }

    private var presentingView: SKView? //a scene only holds its view weakly, and rotating the board needs one

    /// An online game in which this device plays `side`, with no game on the server.
    private func makeLoadedScene(playing side: PieceColor = .white) -> GameScene {
        MultiplayerManager.shared.currentPlayerColor = side
        let scene = GameScene(size: CGSize(width: 900, height: 900))
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 900, height: 900))
        view.presentScene(scene)
        presentingView = view
        return scene
    }

    /// The distinct half-turn positions (0 or 1) the pieces are in, so float rounding in `zRotation` doesn't matter.
    private func pieceHalfTurns(in scene: GameScene) -> Set<Int> {
        var halfTurns = Set<Int>()
        for case let hexagon as HexagonNode in scene.children {
            for case let piece as SKSpriteNode in hexagon.children {
                halfTurns.insert(Int((piece.zRotation / .pi).rounded()) % 2)
            }
        }
        return halfTurns
    }

    // Playing Black keeps this device's side at the bottom by rotating the board a half turn; the
    // pieces have to turn with it or they'd be drawn upside down.
    func testSetBoardRotatedTurnsBoardAndPiecesTogetherAndIsIdempotent() {
        let scene = makeLoadedScene()
        XCTAssertNotNil(scene.view)
        XCTAssertFalse(scene.boardIsRotated)
        XCTAssertEqual(pieceHalfTurns(in: scene), [0])

        scene.setBoardRotatedImmediately(true)
        XCTAssertTrue(scene.boardIsRotated)
        XCTAssertEqual(pieceHalfTurns(in: scene), [1], "every piece should be turned to stay upright in the rotated board")

        scene.setBoardRotatedImmediately(true)
        XCTAssertEqual(pieceHalfTurns(in: scene), [1], "asking for the orientation the board already has must not turn it again")

        scene.setBoardRotatedImmediately(false)
        XCTAssertFalse(scene.boardIsRotated)
        XCTAssertEqual(pieceHalfTurns(in: scene), [0])
    }

    // Playing Black, White's pieces are the opponent's: tapping one selects nothing.
    func testTheOpponentsPiecesCannotBeSelected() {
        let scene = makeLoadedScene(playing: .black)
        XCTAssertTrue(scene.boardIsRotated, "Black plays from the bottom")
        XCTAssertEqual(scene.gameState.currentPlayer, .white)

        guard let fromHexagon = scene.hexagonsByName["f5"] else {
            return XCTFail("expected an f5 hexagon to exist on a freshly-generated board")
        }
        scene.touchDown(atPoint: fromHexagon.position)

        XCTAssertNil(scene.selectedPiece, "White is the opponent's, so tapping its pieces must not select them")
    }

    func testSelectingAndMovingAPawnAdvancesTheTurn() {
        let scene = makeLoadedScene()
        XCTAssertEqual(scene.gameState.currentPlayer, .white)

        guard let fromHexagon = scene.hexagonsByName["f5"], let toHexagon = scene.hexagonsByName["f6"] else {
            return XCTFail("expected f5/f6 hexagons to exist on a freshly-generated board")
        }

        scene.touchDown(atPoint: fromHexagon.position)
        XCTAssertNotNil(scene.selectedPiece, "tapping a piece belonging to the current player should select it")
        XCTAssertTrue(scene.validMoves.contains("f6"), "f5's pawn should be able to advance to f6")

        scene.touchUp(atPoint: toHexagon.position)

        XCTAssertNil(scene.selectedPiece, "the piece should be deselected once the move completes")
        XCTAssertEqual(scene.gameState.currentPlayer, .black, "making a move should advance the turn")
        XCTAssertEqual(scene.gameState[5, 5]?.color, PieceColor.white, "f6 (col 5, row 5) should now hold the moved pawn")
        XCTAssertEqual(scene.gameState[5, 5]?.type, PieceType.pawn)
        XCTAssertNil(scene.gameState[5, 4], "f5 should be empty after the pawn moved away")
    }

    // GameState carries derived state — zobristHash, material totals and slider counts — that is
    // maintained incrementally by makeMove/unmakeMove during CPU search. Real moves go through
    // GameScene.finalizeMove, which writes pieces through the board subscript, and the subscript
    // maintains none of it. Decoding recomputes all three from the board, so a freshly decoded copy
    // is the ground truth to compare the live value against.
    func testDerivedStateStaysCorrectAfterAMovePlayedThroughTheScene() throws {
        let scene = makeLoadedScene()
        guard let fromHexagon = scene.hexagonsByName["f5"], let toHexagon = scene.hexagonsByName["f6"] else {
            return XCTFail("expected f5/f6 hexagons to exist on a freshly-generated board")
        }

        scene.touchDown(atPoint: fromHexagon.position)
        scene.touchUp(atPoint: toHexagon.position)

        let encoded = try JSONEncoder().encode(scene.gameState)
        let truth = try JSONDecoder().decode(GameState.self, from: encoded)

        XCTAssertEqual(scene.gameState.zobristHash, truth.zobristHash,
                       "zobristHash is stale after a move played through the scene")
        XCTAssertEqual(scene.gameState.whiteMaterial, truth.whiteMaterial)
        XCTAssertEqual(scene.gameState.blackMaterial, truth.blackMaterial)
        XCTAssertEqual(scene.gameState.whiteSliderCount, truth.whiteSliderCount)
        XCTAssertEqual(scene.gameState.blackSliderCount, truth.blackSliderCount)
    }

    func testTappingFarOutsideTheBoardDeselectsWithoutMoving() {
        let scene = makeLoadedScene()

        guard let fromHexagon = scene.hexagonsByName["f5"] else {
            return XCTFail("expected an f5 hexagon to exist on a freshly-generated board")
        }

        scene.touchDown(atPoint: fromHexagon.position)
        XCTAssertNotNil(scene.selectedPiece)

        scene.touchDown(atPoint: CGPoint(x: 10_000, y: 10_000))

        XCTAssertNil(scene.selectedPiece, "tapping far outside the board should deselect the current piece")
        XCTAssertEqual(scene.gameState.currentPlayer, .white, "no move was made, so it should still be white's turn")
    }
}
