package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf

// Mirrors the UIApplicationShortcutItemType values declared in the iPhone's Info.plist (Home
// Screen quick actions), and the daily puzzle reminder's tap. Here each is the action of the
// intent a tap starts the window with: a shortcut on the launcher's icon (`AppShortcuts`, which
// hands the launcher the first three) or the reminder's notification (`PuzzleReminderAlarms`).
enum class QuickAction(val rawValue: String) {
  vsCPU("com.hexchess.quickaction.vsCPU"),
  passAndPlay("com.hexchess.quickaction.passAndPlay"),
  online("com.hexchess.quickaction.online"),

  /// A daily puzzle reminder was tapped (`PuzzleReminders`); not a quick action.
  dailyPuzzle("com.hexchess.quickaction.dailyPuzzle");

  companion object {
    fun fromRaw(rawValue: String?): QuickAction? = entries.firstOrNull { it.rawValue == rawValue }
  }
}

// Bridges a launcher shortcut's or a notification's tap (taken in `AppDelegate`, for both a cold
// launch and while already running) to HomeView, which consumes and clears it once handled.
/// What the app was opened for, until the home screen acts on it: a quick action, a game's
/// notification, an invite.
///
/// A link opened is `AppLinks.pending` here (the Swift's `pendingLink`), which `MainActivity` sets.
class QuickActionManager {
  var pendingAction: QuickAction? by mutableStateOf(null)

  /// The code of the online game a notification was tapped for, until the Online page opens it.
  var pendingGame: String? by mutableStateOf(null)

  /// The code of the game an invite link was opened for (`GameLink`), until Join joins it.
  var pendingInvite: String? by mutableStateOf(null)
}

val LocalQuickActionManager = staticCompositionLocalOf { QuickActionManager() }
