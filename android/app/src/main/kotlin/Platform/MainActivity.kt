package com.owlorchard.hexchess

import android.content.Intent
import android.os.Bundle
import android.os.Process
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge

/// The app's one window: `HexChessApp`'s `WindowGroup`.
///
/// One of it, as an iPhone has one scene: `singleTop`, so a link tapped while the app is up comes to
/// this one (`onNewIntent`). It isn't made again for a turn, a fold, a change of size, of Dark Mode
/// or of the text size (`configChanges`, in the manifest): the screen's state (a game being played,
/// a menu page open) is the screen's. Only a change of language makes it again.
class MainActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (!LaunchArguments.read(intent)) { startOver(with = intent); return }
    // DEBUG: which server this run is on, for whoever started it to check (`tools/run-offline.sh`).
    if (BuildConfig.DEBUG) {
      val local = AppEnvironment.localServerURL
      Log.i("HexChess", "launch: " + if (AppEnvironment.isOffline) "offline" + (local?.let { ", local server $it" } ?: "") else "server " + (local ?: AppEnvironment.serverURL))
    }
    Platform.currentActivity = this
    // Drawn to the screen's edges, under the system's bars, which follow Light and Dark.
    enableEdgeToEdge()
    // A link that started the app. Not a window made again, which was handed its link the first time.
    if (savedInstanceState == null) AppLinks.open(intent)
    // A shortcut or a notification that started it; and the launcher's shortcuts, set each time.
    AppDelegate.launched(intent, isRestored = savedInstanceState != null)
    setContent { HexChessApp(composition = Platform.composition) }
  }

  /// A link tapped while the app is open (`.onOpenURL`).
  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    if (!LaunchArguments.read(intent)) { startOver(with = intent); return }
    setIntent(intent)
    AppLinks.open(intent)
    AppDelegate.open(intent)
  }

  /// DEBUG: launch arguments reached a process that had already chosen without them (offline or
  /// the server): ends it and starts it again with them, so they are never ignored
  /// (`LaunchArguments`).
  private fun startOver(with: Intent) {
    val again = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
    with.extras?.let { again.putExtras(it) }
    again.data = with.data
    Log.i("HexChess", "launch: arguments came late, starting over")
    startActivity(again)
    finish()
    Process.killProcess(Process.myPid())
  }

  override fun onDestroy() { if (Platform.currentActivity === this) Platform.currentActivity = null; super.onDestroy() }
}
