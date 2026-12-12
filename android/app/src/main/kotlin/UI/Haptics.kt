package com.owlorchard.hexchess

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/// A tap or a buzz, made to feel as the iPhone's do: its impacts are single short knocks, lighter
/// or firmer, and its notifications two or three in a row.
///
/// Through the phone's vibrator, with the system's own effects where the phone has them (a
/// `CLICK`, a `TICK`), which a phone's maker tunes to its motor. Nothing on a phone with no
/// vibrator, or with touch feedback turned off.
object HapticManager {
  enum class ImpactStyle { light, medium, heavy, soft, rigid }

  enum class NotificationType { success, warning, error }

  /// A piece put down.
  fun playImpact(style: ImpactStyle) {
    val vibrator = vibrator ?: return
    val effect = when (style) {
      ImpactStyle.light, ImpactStyle.soft -> VibrationEffect.EFFECT_TICK
      ImpactStyle.medium, ImpactStyle.rigid -> VibrationEffect.EFFECT_CLICK
      ImpactStyle.heavy -> VibrationEffect.EFFECT_HEAVY_CLICK
    }
    play(vibrator, VibrationEffect.createPredefined(effect))
  }

  /// Check, a win, or a move the rules refuse.
  fun playNotification(type: NotificationType) {
    val vibrator = vibrator ?: return
    // The iPhone's: success is a light knock and a firmer one, a warning a firm one and a
    // lighter, an error three quick ones and a firmer fourth.
    val effect = when (type) {
      NotificationType.success -> wave(longArrayOf(0, 18, 110, 26), intArrayOf(0, 110, 0, 200))
      NotificationType.warning -> wave(longArrayOf(0, 26, 130, 18), intArrayOf(0, 200, 0, 110))
      NotificationType.error -> wave(longArrayOf(0, 16, 70, 16, 70, 16, 70, 28), intArrayOf(0, 150, 0, 150, 0, 150, 0, 230))
    }
    play(vibrator, effect)
  }

  private fun wave(timings: LongArray, amplitudes: IntArray): VibrationEffect {
    val vibrator = vibrator
    return if (vibrator != null && vibrator.hasAmplitudeControl()) {
      VibrationEffect.createWaveform(timings, amplitudes, -1)
    } else {
      VibrationEffect.createWaveform(timings, -1)
    }
  }

  private fun play(vibrator: Vibrator, effect: VibrationEffect) {
    try {
      vibrator.vibrate(effect)
    } catch (_: Exception) {
      // No permission to vibrate, or a phone that refuses the effect: nothing is felt.
    }
  }

  private val vibrator: Vibrator? by lazy {
    if (!Platform.isInstalled) return@lazy null
    val context = Platform.context
    val found = if (Build.VERSION.SDK_INT >= 31) {
      (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
    } else {
      @Suppress("DEPRECATION")
      context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }
    found?.takeIf { it.hasVibrator() }
  }
}
