package com.owlorchard.hexchess

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ProcessLifecycleOwner
import kotlinx.coroutines.launch

/// The daily puzzle's reminders as an Android phone keeps them (`PuzzleReminders.Poster`).
///
/// The iPhone hands its week of notifications to `UNUserNotificationCenter`, which shows each at
/// its time. Android has nothing of the kind: each is an alarm (`AlarmManager`), which wakes
/// `PuzzleReminderReceiver` at its time to post the notification, with the words it was planned
/// with, in the language the app was in then, as on the iPhone.
///
/// The alarms are inexact, which needs no permission: the system may hold one a few minutes to
/// save the battery, and lets it through while the phone dozes. Android forgets an app's alarms
/// when the phone restarts and when the app is updated, so the week is planned again then, and
/// when the phone's time zone changes, nine o'clock having moved (`PuzzleReminderReceiver`).
/// What is waiting is the app's to remember (`pendingKey`): the system keeps no list to ask for.
object PuzzleReminderAlarms : PuzzleReminders.Poster {
  override suspend fun pendingIdentifiers(): List<String> = UserDefaults.standard.stringArray(forKey = pendingKey) ?: emptyList()

  override fun removePending(withIdentifiers: List<String>) {
    if (withIdentifiers.isEmpty()) return
    val context = Platform.context
    val alarms = context.getSystemService(AlarmManager::class.java)
    for (identifier in withIdentifiers) {
      val waiting = PendingIntent.getBroadcast(
        context, 0, alarm(context, identifier), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
      ) ?: continue
      alarms?.cancel(waiting)
      waiting.cancel()
    }
    forget(withIdentifiers)
  }

  override suspend fun add(reminder: PuzzleReminders.Reminder) {
    val context = Platform.context
    val alarms = context.getSystemService(AlarmManager::class.java) ?: return
    val intent = alarm(context, reminder.identifier)
      .putExtra(titleKey, reminder.title)
      .putExtra(bodyKey, reminder.body)
    // One alarm an identifier: the same action is the same alarm, and replaces the one waiting.
    val waiting = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    // By the wall clock, as the iPhone's calendar trigger.
    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, milliseconds(reminder.time), waiting)
    UserDefaults.standard.set((pendingIdentifiers() + reminder.identifier).distinct(), forKey = pendingKey)
  }

  /// A reminder's time has come (`PuzzleReminderReceiver`): it is put before the player, with
  /// the win's sound. Not while the app is open, where the iPhone shows none either (its
  /// `AppDelegate`'s `willPresent`). A tap opens the Puzzles tab (`AppDelegate.open`).
  fun post(context: Context, identifier: String, title: String, body: String) {
    // Its alarm has gone off: nothing of it is left waiting.
    PendingIntent.getBroadcast(context, 0, alarm(context, identifier), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.cancel()
    forget(listOf(identifier))
    val defaults = UserDefaults.standard
    // Turned off, or its puzzle done, with this one still waiting: `refresh` takes those back,
    // but a switch that went back off when the player refused the system's prompt plans nothing
    // again, and an alarm may come due in the moment before a refresh.
    if (!defaults.bool(forKey = SettingsKey.dailyPuzzleReminderEnabled.name)) return
    val day = identifier.removePrefix(PuzzleReminders.identifierPrefix).toIntOrNull()
    if (day != null && defaults.puzzleStreak.result(on = day) != null) return
    if (ProcessLifecycleOwner.get().lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) return
    NotificationManager.post(
      identifier = identifier, title = title, body = body, sound = NotificationManager.Sound.win,
      opening = AppDelegate.intent(context, QuickAction.dailyPuzzle), context = context,
    )
  }

  /// The words a waiting reminder carries.
  fun title(of: Intent): String? = of.getStringExtra(titleKey)
  fun body(of: Intent): String? = of.getStringExtra(bodyKey)

  /// An alarm's time: a reminder's, in the milliseconds the phone's clock counts.
  fun milliseconds(time: Double): Long = Math.round(time * 1000)

  /// What an alarm wakes: the receiver, with the reminder's identifier as its action, by which
  /// one alarm is told from another.
  private fun alarm(context: Context, identifier: String): Intent =
    Intent(context, PuzzleReminderReceiver::class.java).setAction(identifier)

  private fun forget(identifiers: List<String>) {
    val pending = UserDefaults.standard.stringArray(forKey = pendingKey) ?: return
    UserDefaults.standard.set(pending - identifiers.toSet(), forKey = pendingKey)
  }

  /// The identifiers of the reminders waiting, the app's to remember.
  private const val pendingKey = "puzzleReminders.pending"
  private const val titleKey = "title"
  private const val bodyKey = "body"
}

/// Woken by a reminder's alarm, to post it; and by the phone when it has forgotten the alarms or
/// their time has moved, to plan the week again: restarted, the app updated, the time zone
/// changed. The manifest names those three, and asks for RECEIVE_BOOT_COMPLETED for the first.
class PuzzleReminderReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val action = intent.action ?: return
    if (action.startsWith(PuzzleReminders.identifierPrefix)) {
      PuzzleReminderAlarms.post(
        context, identifier = action,
        title = PuzzleReminderAlarms.title(of = intent) ?: return, body = PuzzleReminderAlarms.body(of = intent) ?: return,
      )
    } else if (action in plannedAgainOn) {
      // The puzzles are read off the main thread: the system waits until told it is done.
      val done = goAsync()
      Platform.scope.launch {
        try {
          PuzzleReminders.refresh()
        } finally {
          done.finish()
        }
      }
    }
  }

  companion object {
    val plannedAgainOn = setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIMEZONE_CHANGED)
  }
}
