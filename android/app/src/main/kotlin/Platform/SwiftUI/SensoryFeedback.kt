package com.owlorchard.hexchess

import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalView

/// SwiftUI's `SensoryFeedback`, as far as the app asks for it: the phone's own feedback for
/// something that just happened on screen, as distinct from the game's haptics (`HapticManager`),
/// which are timed to its sounds.
///
///     .sensoryFeedback(.selection, trigger: league)
///     SensoryFeedback(SensoryFeedback.selection, trigger = league)
///
///     .sensoryFeedback(.success, trigger: outcome) { _, outcome in outcome == .won }
///     SensoryFeedback(SensoryFeedback.success, trigger = outcome) { _, outcome -> outcome == won }
///
///     .sensoryFeedback(trigger: landing) { _, landing in landing == nil ? nil : .selection }
///     SensoryFeedback(trigger = landing) { _, landing -> if (landing == null) null else SensoryFeedback.selection }
///
/// Each is the nearest of Android's own (`HapticFeedbackConstants`), played through the view, so
/// the phone's touch-feedback setting turns it down or off as System Haptics does on an iPhone.
enum class SensoryFeedback {
  /// A value ticking over to the next: `.selection`.
  selection,
  /// `.impact(weight: .light)`, `.impact(weight: .medium)` — SwiftUI's plain `.impact` — and `.impact(weight: .heavy)`.
  impactLight, impactMedium, impactHeavy,
  /// Something came off: `.success`.
  success,
  /// Something didn't: `.error`.
  error;

  fun play(view: View) {
    val constant = when (this) {
      selection -> HapticFeedbackConstants.CLOCK_TICK
      impactLight -> HapticFeedbackConstants.KEYBOARD_TAP
      impactMedium -> HapticFeedbackConstants.CONTEXT_CLICK
      impactHeavy -> HapticFeedbackConstants.LONG_PRESS
      success -> if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK
      error -> if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
    }
    view.performHapticFeedback(constant)
  }
}

/// `sensoryFeedback(_:trigger:)`: `feedback` each time `trigger` changes — or, with `condition`,
/// each time it changes to something `condition` says yes to.
@Composable
fun <T> SensoryFeedback(feedback: SensoryFeedback, trigger: T, condition: (old: T, new: T) -> Boolean = { _, _ -> true }) {
  SensoryFeedback(trigger) { old, new -> if (condition(old, new)) feedback else null }
}

/// `sensoryFeedback(trigger:_:)`: whatever `feedback` hands back each time `trigger` changes, or
/// nothing where it hands back null.
@Composable
fun <T> SensoryFeedback(trigger: T, feedback: (old: T, new: T) -> SensoryFeedback?) {
  val view = LocalView.current
  OnChange(trigger) { old, new -> feedback(old, new)?.play(view) }
}
