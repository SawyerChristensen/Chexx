//
//  GameSceneThreadingTests.swift
//  HexChessTests
//
//  Pins the one threading invariant the CPU opponent depends on: the minimax search runs off
//  the main thread. See Phase 7 of REFACTOR_PLAN.md.
//

import XCTest
import Foundation
import SpriteKit
import HexChessKit
@testable import HexChess

/// A `GameCPU` that records which thread its search was called on, then searches for real so the
/// game actually advances.
///
/// It adds mutable state to a class that is `@unchecked Sendable`, so — exactly as `GameCPU`'s own
/// comment requires of a subclass — that state is its own to guard, hence the lock. It is written
/// on the search thread and read on the main thread after the move has landed.
private final class ThreadRecordingCPU: GameCPU {
    private let lock = NSLock()
    private var _searchCount = 0
    private var _sawSearchOnMainThread = false

    var searchCount: Int {
        lock.lock(); defer { lock.unlock() }
        return _searchCount
    }

    var sawSearchOnMainThread: Bool {
        lock.lock(); defer { lock.unlock() }
        return _sawSearchOnMainThread
    }

    override func findMove(gameState: inout GameState) -> Move? {
        let onMain = Thread.isMainThread
        lock.lock()
        _searchCount += 1
        _sawSearchOnMainThread = _sawSearchOnMainThread || onMain
        lock.unlock()
        return super.findMove(gameState: &gameState)
    }
}

final class GameSceneThreadingTests: XCTestCase {
    private var presentingView: SKView? //a scene only holds its view weakly

    override func setUp() async throws {
        try await super.setUp()
        await GameFileStore.shared.flush()
        deleteGameFile(filename: "currentSinglePlayer")
    }

    override func tearDown() async throws {
        await GameFileStore.shared.flush()
        deleteGameFile(filename: "currentSinglePlayer")
        try await super.tearDown()
    }

    /// The CPU's search must never run on the main thread. An `.extraHard` search is allowed up to
    /// three seconds (`GameCPU.minimaxMove`), so on the main thread that is three seconds of frozen
    /// board — a performance bug that no other test in the suite would notice, because the move
    /// played is identical either way.
    ///
    /// What this covers, concretely: `startCPUTurnIfNeeded` handing the search to
    /// `CPUSearchExecutor` rather than calling it inline, and `cpuMakeMove` doing its searching
    /// before it hops to `@MainActor`. The complementary compile-time guard is `cpuMakeMove` being
    /// `nonisolated` and taking its `GameCPU` as a parameter: under the default-MainActor isolation
    /// Phase 7 is headed for, reading `self.gameCPU` in there would move the search onto the main
    /// thread with no error anywhere. This test is what would fail if that happened.
    @MainActor
    func testCPUSearchRunsOffTheMainThread() async throws {
        let scene = GameScene(size: CGSize(width: 900, height: 900), isVsCPU: true, isPassAndPlay: false, isOnlineMultiplayer: false)
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 900, height: 900))
        view.presentScene(scene)
        presentingView = view
        scene.gameState.cpuColor = .white
        XCTAssertEqual(scene.gameState.currentPlayer, .white)

        // Stand in for the engine sceneDidLoad built, so the search reports the thread it ran on.
        let recordingCPU = ThreadRecordingCPU(difficulty: .extraHard)
        scene.gameCPU = recordingCPU

        XCTAssertTrue(Thread.isMainThread, "this test body runs on the main thread, so the search having run elsewhere is meaningful")

        scene.startCPUTurnIfNeeded()
        for _ in 0..<600 where scene.gameState.currentPlayer == .white {
            try await Task.sleep(for: .milliseconds(100))
        }

        XCTAssertEqual(scene.gameState.currentPlayer, .black, "the CPU should have made White's opening move")
        XCTAssertGreaterThan(recordingCPU.searchCount, 0, "the injected engine should be the one that searched, or this test proves nothing")
        XCTAssertFalse(recordingCPU.sawSearchOnMainThread, "the CPU search ran on the main thread — it must run on CPUSearchExecutor, off main")
    }
}
