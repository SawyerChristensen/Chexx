package com.owlorchard.hexchess

//
//  ReviewRequestManager.kt
//  HexChess
//

import android.util.Log
import com.google.android.play.core.ktx.launchReview
import com.google.android.play.core.ktx.requestReview
import com.google.android.play.core.review.ReviewManagerFactory
import kotlin.coroutines.cancellation.CancellationException
import kotlin.time.Duration
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/// Asks for a Play Store review. The app asks whenever a player has done well: won a game against
/// the CPU or another person, or solved the daily puzzle two days running. It keeps no count of
/// its own and no days between asks: whether anything is shown is the system's choice.
/// `AppComposition` builds the one the app uses.
///
/// ANDROID: the ask is Google Play's in-app review, where the iPhone's is the App Store's. How
/// often Play shows it is Play's own affair (it does not say; the App Store says three times a
/// year), and it never shows for an app that did not come from Play. Play has to be asked for the
/// sheet over the network before it can be shown.
///
/// It is the live `ReviewPrompting` (`GameServices`): the Swift says so in an extension, which
/// Kotlin has to say here.
class ReviewRequestManager : ReviewPrompting {
  /// Shown from the activity the player is looking at once `delay` is over, so an app put away in
  /// the meantime asks nothing.
  override fun requestReview(after: Duration) {
    Platform.scope.launch {
      delay(after)
      val activity = Platform.foregroundActivity ?: return@launch
      try {
        val manager = ReviewManagerFactory.create(activity)
        val review = manager.requestReview()
        // Still looking, after Play's answer?
        val shown = Platform.foregroundActivity ?: return@launch
        manager.launchReview(shown, review)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        // No Play Store on the phone, or it could not be reached: nothing is asked.
        Log.i("Review", "Play had no review to ask for: $e")
      }
    }
  }
}
