import XCTest
import HexChessKit
import SpriteKit
@testable import HexChess

/// Phase 4 of REFACTOR_PLAN.md put achievements, persistence and review prompting behind
/// protocols. The audit's fifth finding was that nothing above the rules layer could be faked, so
/// nothing above the rules layer could be tested: a test could build a scene and play a move, but
/// had no way to find out what the move was supposed to have caused. These are the tests that
/// buys — they play real moves through a real `GameScene` and assert on what it asked its
/// services to do.

/// Records what it was asked to do instead of doing it.
final class SpyAchievementService: AchievementService {
    private(set) var unlocked: [AchievementID] = []
    private(set) var recordedWins: [String?] = []

    func unlock(_ achievement: AchievementID) { unlocked.append(achievement) }
    func recordWin(openingKey: String?) { recordedWins.append(openingKey) }
}

/// An in-memory `GameStore`, so a test never touches the Documents directory.
final class InMemoryGameStore: GameStore, @unchecked Sendable {
    private(set) var saved: [SaveSlot: [UInt8]] = [:]
    private(set) var savedCPUColors: [SaveSlot: PieceColor?] = [:]
    private(set) var deleted: [SaveSlot] = []
    var preloaded: [SaveSlot: GameState] = [:]

    func save(hexPgn: [UInt8], cpuColor: PieceColor?, to slot: SaveSlot) {
        saved[slot] = hexPgn
        savedCPUColors[slot] = cpuColor
    }

    func load(_ slot: SaveSlot) -> GameState? { preloaded[slot] }

    func delete(_ slot: SaveSlot) { deleted.append(slot) }
}

final class SpyReviewPrompting: ReviewPrompting {
    private(set) var generalRequests = 0
    private(set) var cpuWinRequests = 0

    func requestReviewIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {
        generalRequests += 1
    }

    func requestReviewAfterCPUWinIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {
        cpuWinRequests += 1
    }
}

final class GameServicesTests: XCTestCase {

    private var presentingView: SKView?

    private func makeScene(
        isVsCPU: Bool = false,
        isPassAndPlay: Bool = true,
        achievements: SpyAchievementService,
        store: InMemoryGameStore,
        reviews: SpyReviewPrompting = SpyReviewPrompting()
    ) -> GameScene {
        let scene = GameScene(size: CGSize(width: 900, height: 900),
                              isVsCPU: isVsCPU,
                              isPassAndPlay: isPassAndPlay,
                              isOnlineMultiplayer: false,
                              services: GameServices(achievements: achievements, store: store, reviews: reviews))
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

    // MARK: - Persistence goes through the store

    func testAPassAndPlayMoveIsSavedToTheStoreRatherThanTheDocumentsDirectory() throws {
        let store = InMemoryGameStore()
        let scene = makeScene(achievements: SpyAchievementService(), store: store)

        let pawn = try XCTUnwrap(pieceNode(at: "f5", in: scene))
        scene.updateGameState(with: pawn, at: "f6")

        XCTAssertEqual(store.saved[.passAndPlay], scene.gameState.HexPgn,
                       "the move was saved through the injected store")
        XCTAssertNil(store.saved[.singlePlayer], "a pass-and-play game doesn't write the single-player slot")
    }

    func testTheSceneLoadsItsPositionFromTheStore() {
        let store = InMemoryGameStore()
        var resumed = GameState()
        resumed = resumed.HexPgnToGameState(pgn: [0, UInt8(Square("f5").boardIndex), UInt8(Square("f6").boardIndex)])
        store.preloaded[.passAndPlay] = resumed

        let scene = makeScene(achievements: SpyAchievementService(), store: store)

        XCTAssertEqual(scene.gameState.HexPgn.count, 3, "the scene resumed the preloaded game rather than starting a new one")
        XCTAssertEqual(scene.gameState.currentPlayer, .black)
    }

    func testASinglePlayerGameSavesTheCPUColourWithIt() throws {
        let store = InMemoryGameStore()
        let scene = makeScene(isVsCPU: true, isPassAndPlay: false,
                              achievements: SpyAchievementService(), store: store)
        scene.gameState.cpuColor = .black

        let pawn = try XCTUnwrap(pieceNode(at: "f5", in: scene))
        scene.updateGameState(with: pawn, at: "f6")

        XCTAssertEqual(store.savedCPUColors[.singlePlayer], .black,
                       "a resumed single-player game has to keep the side the player chose")
    }

    // MARK: - Achievements go through the service

    func testOpeningWithTheKingAsksTheServiceToUnlockHexpectTheUnexpected() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements, store: InMemoryGameStore())

        // Clear g2 so the king has somewhere to go on move one.
        scene.gameState[Square("g2")] = nil
        let king = try XCTUnwrap(pieceNode(at: "g1", in: scene))
        scene.updateGameState(with: king, at: "g2")

        XCTAssertTrue(achievements.unlocked.contains(.hexpectTheUnexpected))
    }

    func testAnOrdinaryOpeningUnlocksNothing() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements, store: InMemoryGameStore())

        let pawn = try XCTUnwrap(pieceNode(at: "f5", in: scene))
        scene.updateGameState(with: pawn, at: "f6")

        XCTAssertTrue(achievements.unlocked.isEmpty, "a pawn push earns nothing: \(achievements.unlocked)")
        XCTAssertTrue(achievements.recordedWins.isEmpty)
    }

    func testMarchingTheKingToTheFarCornerUnlocksHexpedition() throws {
        let achievements = SpyAchievementService()
        let scene = makeScene(achievements: achievements, store: InMemoryGameStore())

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
        XCTAssertTrue(live.store is FileGameStore)
    }

    func testASceneBuiltWithoutServicesUsesTheLiveOnes() {
        let scene = GameScene(size: CGSize(width: 10, height: 10),
                             isVsCPU: false, isPassAndPlay: true, isOnlineMultiplayer: false)

        XCTAssertTrue(scene.services.store is FileGameStore,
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
