import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// Unlocking achievements and recording cross-game progress.
@MainActor
protocol AchievementService: AnyObject {
    func unlock(_ achievement: AchievementID)
    /// Call once per game the local player wins. `openingKey` is that player's own first move.
    func recordWin(openingKey: String?)
    /// The app came to the front: counts the games won since in the iMessage app.
    func appBecameActive()
}

/// Asking for an App Store review, which the system may or may not show.
@MainActor
protocol ReviewPrompting: AnyObject {
    func requestReview(after delay: Duration)
}

extension ReviewPrompting {
    /// Asks once a mate has been seen: its king topples first, which the pop-up would cover.
    func requestReview(showing outcome: Outcome?) {
        if case .checkmate = outcome {
            requestReview(after: BoardView.checkmateTime)
        } else {
            requestReview(after: .zero)
        }
    }
}

/// What a game played here reports to beyond the board. `AppComposition` builds the live ones and
/// puts them in the environment; tests pass spies.
///
/// A struct of protocol values rather than separate parameters, so adding a service later is one
/// field instead of a new argument at every call site.
struct GameServices {
    var achievements: any AchievementService
    var reviews: any ReviewPrompting
    /// The app's one `SoundEffects`, which outlives every game; nil plays nothing.
    var sounds: SoundEffects? = nil
    /// Where every game played is kept, for the profile's Game History; nil keeps none.
    var history: GameHistory? = nil
    /// What shares them with the player's other devices; nil keeps them on this one.
    var historyCloud: HistoryCloud? = nil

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
    func appBecameActive() {}
}

/// Also the app's own offline, so that a UI test which wins finds no pop-up over the board.
final class NoReviewPrompts: ReviewPrompting {
    nonisolated init() {}
    func requestReview(after delay: Duration) {}
}
