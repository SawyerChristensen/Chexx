package com.owlorchard.hexchess

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat

/// The two settings that turn off whatever leans with the phone — the foil on card backs
/// (`CardTilt`) and the metal on the priciest chips (`ChipMetal.Motion`) — and word of either
/// changing, for something that isn't a view to hear.
///
///     UIAccessibility.isReduceMotionEnabled                  MotionSettings.isReduceMotionEnabled
///     ProcessInfo.processInfo.isLowPowerModeEnabled          MotionSettings.isLowPowerModeEnabled
///     NotificationCenter…addObserver(forName:                MotionSettings.onChange { … }
///       reduceMotionStatusDidChangeNotification / NSProcessInfoPowerStateDidChange…)
object MotionSettings {
  /// Android's "Remove animations".
  val isReduceMotionEnabled: Boolean get() = Platform.isInstalled && reducesMotion(Platform.context)

  /// Android's Battery Saver.
  val isLowPowerModeEnabled: Boolean
    get() = Platform.isInstalled && (Platform.context.getSystemService(Context.POWER_SERVICE) as? PowerManager)?.isPowerSaveMode == true

  private val observers = mutableListOf<() -> Unit>()
  private var listening = false

  /// `action`, on the main thread, each time either setting changes, for as long as the app runs.
  fun onChange(action: () -> Unit) {
    observers.add(action)
    if (listening || !Platform.isInstalled) return
    listening = true
    val main = Handler(Looper.getMainLooper())
    val told = Runnable { for (observer in observers.toList()) observer() }
    val context = Platform.context
    context.contentResolver.registerContentObserver(
      Settings.Global.getUriFor(Settings.Global.ANIMATOR_DURATION_SCALE), false,
      object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) = told.run()
      },
    )
    ContextCompat.registerReceiver(
      context,
      object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
          main.post(told)
        }
      },
      IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED),
      ContextCompat.RECEIVER_NOT_EXPORTED,
    )
  }
}

/// Android's "Remove animations" (Settings › Accessibility), which sets the animator scale to zero.
fun reducesMotion(context: android.content.Context): Boolean =
  android.provider.Settings.Global.getFloat(context.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
