package com.owlorchard.hexchess

import android.content.Context
import android.content.Intent

/// What the iPhone's `AppDelegate` does with a tap that opens the app, for the intent an Android
/// tap starts the window with, or hands it while it is up: a shortcut on the launcher's icon
/// (`AppShortcuts`, the iPhone's Home Screen quick actions), the daily puzzle's reminder
/// (`PuzzleReminderAlarms`), or a notification about an online game. `MainActivity` calls
/// `launched` as it is made and `open` for an intent that comes later. A link tapped is
/// `AppLinks`'s.
///
/// ANDROID: the rest of the Swift's is elsewhere or not here: the push token goes from
/// `NotificationManager.onDeviceToken` to the account (`Platform.composition`), and there is no
/// Google sign-in callback to pass on.
object AppDelegate {
  /// The window was made (`application(_:didFinishLaunchingWithOptions:)`). `isRestored`: made
  /// again for a change of language, or after Android put the app away to save memory, with the
  /// intent it was first made with, which was acted on then.
  fun launched(intent: Intent?, isRestored: Boolean) {
    // Each time, since the shortcuts' titles are in the language the app is in now.
    AppShortcuts.publish()
    // The app's phase, by which the home screen plans the puzzle's reminders again each time the
    // app comes to the front (`LocalScenePhase`).
    ScenePhase.watch()
    if (!isRestored) open(intent)
  }

  /// A shortcut or a notification tapped, at a launch or while the app was already running: what
  /// it asks for is kept for the home screen (`QuickActionManager`), which acts on it and clears
  /// it. An intent that asks for nothing (the launcher's own, a link) changes nothing.
  fun open(intent: Intent?, quickActions: QuickActionManager = Platform.composition.quickActions) {
    intent ?: return
    // The app brought back from the Recents screen is started with the intent it first had: a
    // tap already acted on.
    if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
    AppShortcuts.reportUsed(action = intent.action)
    open(
      action = intent.action, userInfo = mapOf(GameNotification.gameKey to intent.getStringExtra(GameNotification.gameKey)),
      quickActions = quickActions,
    )
  }

  /// A tap, by its intent's action and what it carries. A notification about an online game (a
  /// move, a resignation, a draw) opens that game; a shortcut its page of the menu, and the
  /// daily puzzle's reminder the Puzzles tab, each named by its `QuickAction`.
  fun open(action: String?, userInfo: Map<String, Any?>, quickActions: QuickActionManager) {
    val game = GameNotification.game(`in` = userInfo)
    if (game != null) {
      quickActions.pendingGame = game
    } else {
      QuickAction.fromRaw(action)?.let { quickActions.pendingAction = it }
    }
  }

  /// The intent that starts the app's window asking for `action`: a shortcut's, and what a tap
  /// on the daily puzzle's reminder sends. The window is the one there is, if there is one
  /// (`MainActivity` is `singleTop`), and hears of it in `onNewIntent`.
  fun intent(context: Context, action: QuickAction): Intent =
    Intent(context, MainActivity::class.java).setAction(action.rawValue).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

  /// The intent a tap on a notification about the online game with this code sends.
  fun intent(context: Context, game: String): Intent =
    Intent(context, MainActivity::class.java).setAction(GameNotification.action)
      .putExtra(GameNotification.gameKey, game).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
}

/// A notification from the server about an online game (`Backend/cloudflare/src/push/push.ts`):
/// the opponent moved, resigned, offered a draw or accepted this player's, with the game's code as
/// `gameId`.
///
// ANDROID: only the tap is here. No such notification arrives until the app is registered with
// Google's push (`NotificationManager.deviceToken`); what takes one then posts it with
// `NotificationManager.post(…, opening = AppDelegate.intent(context, game = code))`, or leaves it
// to Google's library, whose tap carries the push's own `gameId` to the window the same way. The
// Swift's `presentation(of:)`, how one is shown while the app is open, comes with it.
object GameNotification {
  /// What the game's code is carried under: the server's name for it, in a push and on a tap.
  const val gameKey = "gameId"

  /// The action of a tap on one the app posted itself.
  const val action = "com.hexchess.notification.game"

  fun game(`in`: Map<String, Any?>): String? = (`in`[gameKey] as? String)?.takeIf { it.isNotEmpty() }
}
