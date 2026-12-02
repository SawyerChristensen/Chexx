import XCTest
import HexChessKit
import SpriteKit
@testable import HexChess

/// Phase 4 of REFACTOR_PLAN.md put achievements and review prompting behind
/// protocols. The audit's fifth finding was that nothing above the rules layer could be faked, so
/// nothing above the rules layer could be tested: a test could build a scene and play a move, but
/// had no way to find out what the move was supposed to have caused. These are the tests that
/// buys — they play real moves through a real `GameScene` and assert on what it asked its
/// services to do.

@MainActor
final class GameServicesTests: XCTestCase {

    private var presentingView: SKView?

    override func tearDown() {
        MultiplayerManager.shared.currentPlayerColor = nil
        super.tearDown()
    }

    /// An online game in which this device plays White, with no game on the server.
    private func makeScene(
        achievements: SpyAchievementService,
        reviews: SpyReviewPrompting = SpyReviewPrompting()
    ) -> GameScene {
        MultiplayerManager.shared.currentPlayerColor = .white
        let scene = GameScene(size: CGSize(width: 900, height: 900),
                              services: GameServices(achievements: achievements, reviews: reviews))
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 900, height: 900))
        view.presentScene(scene)
        presentingView = view
        return scene
    }

    /// The node for the piece standing on `square`, which is how the scene's move entry point
    /// identifies what is moving.
    private func pieceNode(at square: Square, in scene: GameScene) -> SKSpriteNode? {
        scene.findPieceNode(at: square.algebraic)
    }

    // MARK: - Achievements go through the service

    func testOpeningWithTheKingAsksTheServiceToUnlockHexpectTheUnexpected() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements)

        // Clear g2 so the king has somewhere to go on move one.
        scene.gameState[Square("g2")] = nil
        let king = try XCTUnwrap(pieceNode(at: "g1", in: scene))
        scene.updateGameState(with: king, at: "g2")

        XCTAssertTrue(achievements.unlocked.contains(.hexpectTheUnexpected))
    }

    func testAnOrdinaryOpeningUnlocksNothing() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements)

        let pawn = try XCTUnwrap(pieceNode(at: "f5", in: scene))
        scene.updateGameState(with: pawn, at: "f6")

        XCTAssertTrue(achievements.unlocked.isEmpty, "a pawn push earns nothing: \(achievements.unlocked)")
        XCTAssertTrue(achievements.recordedWins.isEmpty)
    }

    func testMarchingTheKingToTheFarCornerUnlocksHexpedition() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements)

        // Put White's king one step from Black's starting square, with that square empty.
        scene.gameState = {
            var state = scene.gameState
            state[Square("g1")] = nil
            state[Square("g10")] = nil
            state[Square("g9")] = Piece(color: .white, type: .king, hasMoved: true)
            state.whiteKingPosition = "g9"
            return state
        }()
        scene.removeAllPieces(scene: scene)
        scene.placePieces(scene: scene, gameState: scene.gameState)

        let king = try XCTUnwrap(pieceNode(at: "g9", in: scene))
        scene.updateGameState(with: king, at: "g10")

        XCTAssertTrue(achievements.unlocked.contains(.hexpedition))
    }

    // MARK: - The services are swappable at all

    @MainActor
    func testTheLiveServicesAreTheRealThings() {
        let live = GameServices.live

        XCTAssertTrue(live.achievements === AchievementManager.shared)
        XCTAssertTrue(live.reviews === ReviewRequestManager.shared)
    }

    func testASceneBuiltWithoutServicesUsesTheLiveOnes() {
        let scene = GameScene(size: CGSize(width: 10, height: 10))

        XCTAssertTrue(scene.services.achievements === AchievementManager.shared,
                      "the default argument is what keeps every existing caller unchanged")
    }
}

/// The audit's fifth finding also covered the user-defaults keys: raw string literals across eight
/// files, where a typo reads back as the default and is silently never seen again.
final class SettingsKeyTests: XCTestCase {

    func testKeyNamesAreTheirCaseNames() {
        // The names are the keys shipped builds have already written, so they can't drift.
        XCTAssertEqual(SettingsKey.soundEffectsEnabled.name, "soundEffectsEnabled")
        XCTAssertEqual(SettingsKey.singlePlayerHumanColor.name, "singlePlayerHumanColor")
        XCTAssertEqual(SettingsKey.mostRecentGameId.name, "mostRecentGameId")
        XCTAssertEqual(SettingsKey.eloScore.name, "eloScore")
    }

    func testEveryKeyIsDistinct() {
        let names = SettingsKey.allCases.map(\.name)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testTheTypedAccessorsReadAndWriteTheSameKeyAsTheRawOnes() {
        let defaults = UserDefaults.standard
        let key = SettingsKey.hasEnteredOnlineGame
        let original = defaults.bool(for: key)
        defer { defaults.set(original, for: key) }

        defaults.set(true, for: key)
        XCTAssertTrue(defaults.bool(forKey: "hasEnteredOnlineGame"), "the typed setter writes the documented key")

        defaults.set(false, forKey: "hasEnteredOnlineGame")
        XCTAssertFalse(defaults.bool(for: key), "the typed getter reads it back")
    }
}

/// The audit's second finding: there were two live `AuthViewModel`s.
final class AuthViewModelInstanceTests: XCTestCase {

    /// `init` is private, so this is the only one there can be. If someone adds a second
    /// `AuthViewModel()` somewhere, it stops compiling rather than quietly hitting Firestore
    /// twice at launch and agreeing about the player's Elo only via UserDefaults.
    @MainActor
    func testThereIsExactlyOneAuthViewModel() {
        XCTAssertTrue(AuthViewModel.shared === AuthViewModel.shared)
    }
}
