package com.owlorchard.hexchess

import java.time.Instant
import java.time.LocalTime
import java.time.ZonedDateTime
import java.util.Calendar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/// A notification each morning that the day's puzzle is ready, a week ahead, when the player has
/// turned them on (`SettingsKey.dailyPuzzleReminderEnabled`).
///
/// Each is written for its own puzzle, whose move it is and what to find, and for the streak when
/// there is one to keep. They are planned again whenever the app comes to the front and a puzzle
/// is finished, so a day already done is never announced, and a player who stops opening the app
/// stops hearing from it after a week. Tapping one opens the Puzzles tab (`AppDelegate`).
object PuzzleReminders {
  /// What one reminder says, and when.
  data class Reminder(
    /// As `DailyPuzzles.day(for:)` counts them.
    val day: Int,
    val time: Double,
    val solver: Side,
    val goal: DailyPuzzle.Goal,
    /// The streak the day's puzzle would add to, or 0 if there is none by then.
    val streak: Int,
  ) {
    val title: String
      get() = if (streak >= 2) L("Keep your %lld-day streak going", streak) else L("Your daily puzzle is ready")

    val body: String
      get() = when (goal) {
        DailyPuzzle.Goal.mate ->
          if (solver == Side.white) L("White to move. Can you find the checkmate?") else L("Black to move. Can you find the checkmate?")
        DailyPuzzle.Goal.material ->
          if (solver == Side.white) L("White to move. Can you win material?") else L("Black to move. Can you win material?")
      }

    /// What the system knows this reminder by.
    val identifier: String get() = identifierPrefix + day.toString()
  }

  /// The hour, on the player's clock, that each day's reminder comes at.
  const val hour = 9
  const val daysAhead = 7

  /// Every reminder's identifier starts with this, so they can be told from other notifications.
  const val identifierPrefix = "dailyPuzzle."

  /// The reminders still to come over the next week: each day's at `hour`, but none that has
  /// passed, and none for a day whose puzzle is done.
  fun plan(
    from: Double, calendar: Calendar = Calendar.getInstance(), puzzles: List<DailyPuzzle>, streak: PuzzleStreak,
  ): List<Reminder> {
    if (puzzles.isEmpty()) return emptyList()
    val zone = calendar.timeZone.toZoneId()
    val today = Instant.ofEpochMilli(Math.round(from * 1000)).atZone(zone).toLocalDate()
    return (0 until daysAhead).mapNotNull { offset ->
      // Nine on that day's clock, or where the clocks skip it, the first moment after.
      val time = ZonedDateTime.of(today.plusDays(offset.toLong()), LocalTime.of(hour, 0), zone).toInstant().toEpochMilli() / 1000.0
      if (time <= from) return@mapNotNull null
      val day = DailyPuzzles.day(time, calendar.timeZone)
      if (streak.result(on = day) != null) return@mapNotNull null
      val index = DailyPuzzles.index(time, calendar.timeZone, count = puzzles.size)
      Reminder(
        day = day, time = time, solver = puzzles[index].solver, goal = puzzles[index].goal,
        streak = streak.count(on = day),
      )
    }
  }

  /// Whatever puts a reminder before the player at its time, and takes back the ones planned.
  ///
  /// ANDROID: on the iPhone it is `UNUserNotificationCenter`, which keeps a week of them itself.
  /// Here it is `PuzzleReminderAlarms`: an alarm for each (`AlarmManager`), a receiver that posts
  /// the notification with the win's sound, and the alarms set again after the phone restarts.
  interface Poster {
    /// The identifiers of the notifications still to come.
    suspend fun pendingIdentifiers(): List<String>

    fun removePending(withIdentifiers: List<String>)

    suspend fun add(reminder: Reminder)
  }

  /// The phone's own; none where there is no phone (a test, a `@Preview`), and then `refresh`
  /// does nothing and the Puzzles tab offers no reminder.
  var poster: Poster? = if (Platform.isInstalled) PuzzleReminderAlarms else null

  /// ANDROID: one `refresh` at a time. The Swift's runs on the main actor and hands the week to
  /// the system in a moment; here each waits on the phone's disk, and two at once could leave a
  /// week planned by the one that began before the player turned the reminders off.
  private val refreshing = Mutex()

  /// Plans the week's reminders again, or takes them all away while they are off. Never under
  /// test: no test should leave notifications on a phone.
  suspend fun refresh(defaults: UserDefaults = UserDefaults.standard) {
    if (AppEnvironment.isOffline) return
    val center = poster ?: return
    refreshing.withLock {
      refresh(
        center = center,
        isEnabled = { defaults.bool(forKey = SettingsKey.dailyPuzzleReminderEnabled.name) },
        puzzles = { shippedPuzzles() },
        streak = { defaults.puzzleStreak },
      )
    }
  }

  /// `refresh`'s work, with what it reads handed in, so that a test can hand in its own: every
  /// reminder still to come is taken back, and while they are on the week from `now` is planned.
  suspend fun refresh(
    center: Poster, isEnabled: () -> Boolean, puzzles: suspend () -> List<DailyPuzzle>, streak: () -> PuzzleStreak,
    now: Double = System.currentTimeMillis() / 1000.0, calendar: Calendar = Calendar.getInstance(),
  ) {
    val pending = center.pendingIdentifiers()
    center.removePending(withIdentifiers = pending.filter { it.startsWith(identifierPrefix) })
    if (!isEnabled()) return
    val shipped = puzzles()
    val reminders = plan(from = now, calendar = calendar, puzzles = shipped, streak = streak())
    for (reminder in reminders) {
      runCatching { center.add(reminder) }
    }
  }

  /// The shipped puzzles, read off the main thread: a year of them took 16 ms of it on an iPhone
  /// 17 (Sawyer, December 2026), each time the app came to the front, and at launch while the
  /// launch animation was beginning.
  private suspend fun shippedPuzzles(): List<DailyPuzzle> = withContext(Dispatchers.Default) { PuzzleSession.shipped() }
}
