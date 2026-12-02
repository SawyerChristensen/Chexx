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
//  These are the ones the scene uses that have observable side effects worth asserting on.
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
    var reviews: ReviewPrompting

    /// What the app runs with.
    static var live: GameServices {
        GameServices(achievements: AchievementManager.shared,
                     reviews: ReviewRequestManager.shared)
    }
}

// MARK: - The live implementations

extension AchievementManager: AchievementService {}

extension ReviewRequestManager: ReviewPrompting {}
