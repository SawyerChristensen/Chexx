import Foundation
import SwiftUI

/// Unlocking achievements and recording cross-game progress.
@MainActor
protocol AchievementService: AnyObject {
    func unlock(_ achievement: AchievementID)
    /// Call once per game the local player wins. `openingKey` is that player's own first move.
    func recordWin(openingKey: String?)
}

/// Asking for an App Store review, which has its own rules about when that is appropriate.
@MainActor
protocol ReviewPrompting: AnyObject {
    func requestReviewIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?)
    func requestReviewAfterCPUWinIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?)
}

/// What a game played here reports to beyond the board. `AppComposition` builds the live ones and
/// puts them in the environment; tests pass spies.
///
/// A struct of protocol values rather than separate parameters, so adding a service later is one
/// field instead of a new argument at every call site.
struct GameServices {
    var achievements: any AchievementService
    var reviews: any ReviewPrompting

    /// Reports to nothing: the environment's value until the app puts the live services there.
    static let disconnected = GameServices(achievements: NoAchievements(), reviews: NoReviewPrompts())
}

extension EnvironmentValues {
    @Entry var gameServices = GameServices.disconnected
}

// MARK: - The live implementations

extension AchievementManager: AchievementService {}

extension ReviewRequestManager: ReviewPrompting {}

// MARK: - Reporting to nothing

private final class NoAchievements: AchievementService {
    nonisolated init() {}
    func unlock(_ achievement: AchievementID) {}
    func recordWin(openingKey: String?) {}
}

private final class NoReviewPrompts: ReviewPrompting {
    nonisolated init() {}
    func requestReviewIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {}
    func requestReviewAfterCPUWinIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {}
}
