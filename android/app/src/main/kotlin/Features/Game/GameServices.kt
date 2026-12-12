package com.owlorchard.hexchess

import androidx.compose.runtime.staticCompositionLocalOf
import kotlin.time.Duration

/// Unlocking achievements and recording cross-game progress.
///
/// The Swift makes `AchievementManager` one of these in an extension; a Kotlin class says so where
/// it is declared: `class AchievementManager : AchievementService`.
interface AchievementService {
    fun unlock(achievement: AchievementID)

    /// Call once per game the local player wins. `openingKey` is that player's own first move.
    fun recordWin(openingKey: String?)
}

/// Asking for a store review, which the system may or may not show.
///
/// As `AchievementService`: `class ReviewRequestManager : ReviewPrompting`. The Swift's `Duration`
/// is `kotlin.time.Duration`.
interface ReviewPrompting {
    fun requestReview(after: Duration)
}

/// Asks once a mate has been seen: its king topples first, which the pop-up would cover.
fun ReviewPrompting.requestReview(showing: Outcome?) {
    if (showing is Outcome.checkmate) {
        requestReview(after = BoardView.checkmateTime)
    } else {
        requestReview(after = Duration.ZERO)
    }
}

/// What a game played here reports to beyond the board. `AppComposition` builds the live ones and
/// puts them in the environment (`LocalGameServices`); tests pass spies.
///
/// A class of interface values rather than separate parameters, so adding a service later is one
/// field instead of a new argument at every call site.
data class GameServices(
    val achievements: AchievementService,
    val reviews: ReviewPrompting,
    /// The app's one `SoundEffects`, which outlives every game; nil plays nothing.
    val sounds: SoundEffects? = null,
) {
    companion object {
        /// Reports to nothing: the environment's value until the app puts the live services there.
        val disconnected = GameServices(achievements = NoAchievements(), reviews = NoReviewPrompts())
    }
}

/// The Swift's `@Environment(\.gameServices)`.
val LocalGameServices = staticCompositionLocalOf { GameServices.disconnected }

// MARK: - Reporting to nothing

private class NoAchievements : AchievementService {
    override fun unlock(achievement: AchievementID) {}
    override fun recordWin(openingKey: String?) {}
}

/// Also the app's own offline, so that a UI test which wins finds no pop-up over the board.
class NoReviewPrompts : ReviewPrompting {
    override fun requestReview(after: Duration) {}
}
