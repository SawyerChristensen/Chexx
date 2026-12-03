import Foundation
import HexChessCore
import HexChessEngine
import HexChessFormats
import XCTest
@testable import HexChess

/// Playing the CPU: the menu's choices reaching the game, and the board staying alive while the
/// CPU thinks.
@MainActor
final class CPUModeTests: XCTestCase {
    private var saves: SavedGames!
    private var defaults: UserDefaults!
    private let suite = "CPUModeTests"

    override func setUpWithError() throws {
        saves = SavedGames(directory: try TestGames.folder())
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: saves.directory)
        defaults.removePersistentDomain(forName: suite)
    }

    private func begin(_ setup: GameSetup) throws -> (GameController, CPUMode) {
        let controller = setup.makeController(services: .disconnected, saves: saves, defaults: defaults)
        return (controller, try XCTUnwrap(controller.mode as? CPUMode))
    }

    private func choose(side: String, level: String) {
        defaults.set(side, forKey: SettingsKey.singlePlayerHumanColor.name)
        defaults.set(level, forKey: SettingsKey.cpuLevel.name)
    }

    // MARK: - The menu's choices

    func testUntilChosenThePersonPlaysWhiteAgainstMedium() throws {
        let (_, mode) = try begin(.cpu(resume: false))

        XCTAssertEqual(mode.person, .white)
        XCTAssertEqual(mode.level, .medium)
        XCTAssertEqual(mode.players, Players(white: .person, black: .cpu))
    }

    func testANewGameTakesTheSideAndLevelChosenInTheMenu() throws {
        choose(side: "black", level: "extraHard")

        let (controller, mode) = try begin(.cpu(resume: false))

        XCTAssertEqual(mode.level, .extraHard)
        XCTAssertEqual(controller.orientation, .black, "the board faces the person")
        XCTAssertEqual(mode.savedOpponent, .cpu(side: .white, level: "extraHard"))
        controller.stop()
    }

    func testAResumedGameKeepsTheSideAndLevelItBeganWith() throws {
        let moves = Variant.glinski.moves("f5 f6")
        saves.save(SavedGame(variant: Variant.glinski.id, rulesRevision: 2, moves: moves,
                             opponent: .cpu(side: .white, level: "hard"), savedAt: Date()), to: .singlePlayer)
        choose(side: "white", level: "easy")

        let (controller, mode) = try begin(.cpu(resume: true))

        XCTAssertEqual(mode.person, .black)
        XCTAssertEqual(mode.level, .hard)
        XCTAssertEqual(controller.game.moves, moves)
    }

    func testA1xGameKeepsItsSideAndTakesTheChosenLevel() throws {
        // 1.x recorded the CPU's side, but had only the one level.
        let bytes = try HexPgnV1.bytes(for: Variant.glinski.moves("f5 f6"))
        let file = #"{"date":"2026-09-21T14:13:20Z","hexPgn":\#(bytes),"cpuColor":"white"}"#
        try Data(file.utf8).write(to: saves.directory.appendingPathComponent(SaveSlot.singlePlayer.filename))
        choose(side: "white", level: "hard")

        let (controller, mode) = try begin(.cpu(resume: true))

        XCTAssertEqual(mode.person, .black)
        XCTAssertEqual(mode.level, .hard)
        XCTAssertEqual(controller.game.moves.count, 1)
    }

    func testANewGameThrowsAwayTheSavedOne() throws {
        saves.save(SavedGame(variant: Variant.glinski.id, rulesRevision: 2, moves: Variant.glinski.moves("f5 f6"),
                             opponent: .cpu(side: .black, level: "medium"), savedAt: Date()), to: .singlePlayer)

        let (controller, _) = try begin(.cpu(resume: false))

        XCTAssertTrue(controller.game.moves.isEmpty)
        XCTAssertFalse(saves.exists(.singlePlayer))
    }

    // MARK: - Off the main thread

    /// A search on the main thread plays the very same move, so nothing but the clock can tell:
    /// the board would freeze for as long as the CPU thought.
    func testTheMainThreadKeepsRunningWhileTheCPUThinks() async throws {
        // Out of the opening book, where Extra Hard thinks for its full two seconds.
        let game = try Game(.glinski, replaying: Array(TestGames.whiteMatesInNine.prefix(8)))
        let mode = CPUMode(person: .black, level: .extraHard, variant: .glinski, pace: .zero)
        let heartbeat = Heartbeat()

        let started = ContinuousClock.now
        let move = await mode.opponentMove(in: game)
        let thinking = ContinuousClock.now - started
        heartbeat.stop()

        XCTAssertNotNil(move)
        XCTAssertGreaterThan(thinking, .milliseconds(500), "too quick to tell")
        XCTAssertLessThan(heartbeat.longestGap, .milliseconds(250), "the main thread stopped while the CPU thought")
    }

    func testTheCPUWaitsForThePersonsPieceToLand() async throws {
        let mode = CPUMode(person: .black, level: .easy, variant: .glinski, pace: .milliseconds(400))
        let started = ContinuousClock.now

        let move = await mode.opponentMove(in: Game(.glinski))  // from the book: no thinking

        XCTAssertNotNil(move)
        XCTAssertGreaterThanOrEqual(ContinuousClock.now - started, .milliseconds(400))
    }
}

/// Ticks on the main actor every 10 ms, and keeps the longest wait between two ticks.
@MainActor
private final class Heartbeat {
    private(set) var longestGap = Duration.zero
    private var task: Task<Void, Never>?

    init() {
        task = Task { [weak self] in
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(10))
                let now = ContinuousClock.now
                guard let self else { return }
                longestGap = max(longestGap, now - last)
                last = now
            }
        }
    }

    func stop() {
        task?.cancel()
    }
}
