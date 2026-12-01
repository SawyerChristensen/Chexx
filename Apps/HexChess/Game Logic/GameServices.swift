//
//  GameServices.swift
//  HexChess
//
//  Introduced by Phase 4 of REFACTOR_PLAN.md.
//
//  The audit's fifth finding, the other half: there were no injection seams. `GameScene` reached
//  out to `AchievementManager.shared`, `GameCenterManager.shared`, `ReviewRequestManager.shared`
//  and three free functions over a file-store queue, named by magic filenames. Nothing above the
//  rules layer could be faked, so nothing above the rules layer could be tested — a test could
//  build a scene and play a move, but not find out what the move was supposed to have caused.
//
//  These are the three the scene uses that have observable side effects worth asserting on.
//  Audio and haptics are deliberately left alone: a test has nothing to say about them, and
//  `AudioManager` is already an injectable instance rather than a singleton.
//

import Foundation
import HexChessKit

/// Unlocking achievements and recording cross-game progress.
///
/// Not `@MainActor`-isolated, even though every implementation and caller is on the main thread:
/// `GameScene.init` is not isolated under the Swift 5 language mode, so an isolated default
/// argument of `.live` would not compile there. Phase 7 is where isolation gets stated properly
/// across the app rather than annotated piecemeal here.
protocol AchievementService: AnyObject {
    func unlock(_ achievement: AchievementID)
    /// Call once per game the local player wins. `openingKey` is that player's own first move.
    func recordWin(openingKey: String?)
}

/// Where a game in progress lives between launches.
///
/// The filenames were magic strings at ten call sites; `SaveSlot` names the two that exist.
protocol GameStore: Sendable {
    func save(hexPgn: [UInt8], cpuColor: PieceColor?, to slot: SaveSlot)
    func load(_ slot: SaveSlot) -> GameState?
    func delete(_ slot: SaveSlot)
}

/// The two resumable games the app keeps on disk, one per local game mode.
enum SaveSlot: String, CaseIterable, Sendable {
    case singlePlayer = "currentSinglePlayer"
    case passAndPlay = "currentPassAndPlay"

    var filename: String { rawValue }
}

/// Asking for an App Store review, which has its own rules about when that is appropriate.
protocol ReviewPrompting: AnyObject {
    func requestReviewIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?)
    func requestReviewAfterCPUWinIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?)
}

/// Everything `GameScene` reaches outside itself that a test might want to stand in for.
///
/// A struct of protocol values rather than constructor parameters, so adding a service later is
/// one field instead of a new argument at every `GameScene(...)` call site.
struct GameServices {
    var achievements: AchievementService
    var store: GameStore
    var reviews: ReviewPrompting

    /// What the app runs with.
    static var live: GameServices {
        GameServices(achievements: AchievementManager.shared,
                     store: FileGameStore(),
                     reviews: ReviewRequestManager.shared)
    }
}

// MARK: - The live implementations

extension AchievementManager: AchievementService {}

extension ReviewRequestManager: ReviewPrompting {}

/// The real store: the JSON-on-disk one the free `saveGameStateToFile`/`loadGameStateFromFile`/
/// `deleteGameFile` functions have always written, now behind the protocol.
struct FileGameStore: GameStore {
    func save(hexPgn: [UInt8], cpuColor: PieceColor?, to slot: SaveSlot) {
        saveGameStateToFile(hexPgn: hexPgn, cpuColor: cpuColor, to: slot.filename)
    }

    func load(_ slot: SaveSlot) -> GameState? {
        loadGameStateFromFile(from: slot.filename)
    }

    func delete(_ slot: SaveSlot) {
        deleteGameFile(filename: slot.filename)
    }
}
