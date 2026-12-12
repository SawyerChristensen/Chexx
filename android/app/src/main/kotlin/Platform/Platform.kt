package com.owlorchard.hexchess

import android.app.Application
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.lifecycle.Lifecycle
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope

/// The application, for everything that isn't a view to reach the system through.
class HexChessApplication : Application() {
  override fun onCreate() {
    super.onCreate()
    Platform.install(this)
  }
}

object Platform {
  lateinit var context: Context
    private set

  val isInstalled: Boolean get() = ::context.isInitialized

  /// Where the app's own work runs that no screen owns: the Swift's `Task { @MainActor in … }`.
  /// On the main thread unless it moves itself off.
  val scope: CoroutineScope = MainScope()

  /// The activity the app is drawn in, for what Google's side of the phone will only show from one:
  /// Play Games sign-in, a permission prompt, the review prompt, a share sheet. `MainActivity` sets
  /// it as it's made and clears it as it goes; nil in between and in a `@Preview`. Main thread only.
  var currentActivity: ComponentActivity? = null

  /// `currentActivity` while the player is looking at it, or nil.
  val foregroundActivity: ComponentActivity?
    get() = currentActivity?.takeIf { it.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }

  /// The app's long-lived objects (`AppComposition`), built once for the process, the first time
  /// the window asks: after `MainActivity` has read the launch arguments, which decide between
  /// the server and the in-memory stand-ins. A window made again (a change of language) finds the
  /// same account, lobby and sounds.
  val composition: AppComposition by lazy {
    AppComposition().also { app ->
      // A push token, when there is one, goes to the server with the player's device.
      NotificationManager.onDeviceToken = { token -> app.account.setDeviceToken(token) }
      NotificationManager.registerForRemoteNotifications()
    }
  }

  fun install(context: Context) {
    this.context = context.applicationContext
    AppleStrings.install(this.context)
    // The channels a notification is posted on, made before any can arrive.
    NotificationManager.createChannels(this.context)
  }
}
