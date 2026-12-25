package com.owlorchard.hexchess

import java.time.Instant
import java.time.LocalTime
import java.time.ZonedDateTime
import java.util.Calendar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/// A notification in the morning that the day's puzzle is ready, when the player has turned them on
/// (`SettingsKey.dailyPuzzleReminderEnabled`), and never so many as to annoy (Sawyer, December 2026).
///
/// With a streak, every morning there is one to keep, and once more the morning after a day was
/// missed and it ended, to start another. Without one, a single morning, the day after they were
/// turned on, and then none until a puzzle is solved. Each is written for its own puzzle, whose
/// move it is and what to find. They are planned again whenever the app comes to the front and a
/// puzzle is finished, so a day already done is never announced. Tapping one opens the Puzzles tab
/// (`AppDelegate`).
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
    /// The streak ended the day before: this one, the last, asks for another.
    val streakEnded: Boolean = false,
  ) {
    val title: String
      get() = if (streak >= 2) L("Keep your %lld-day streak going!", streak) else L("Your daily puzzle is ready!")

    val body: String
      get() = if (streakEnded) L("Solve it to start another streak.") else when (goal) {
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

  /// Every reminder's identifier starts with this, so they can be told from other notifications.
  const val identifierPrefix = "dailyPuzzle."

  /// The reminders still to come, each at `hour`: none that has passed, and none for a day whose
  /// puzzle is done.
  ///
  /// - Parameter lastPlanned: the last day one was planned for since reminders were turned on, nil
  ///   if none was. It is how a player without a streak is reminded once and not again.
  fun plan(
    from: Double, calendar: Calendar = Calendar.getInstance(), puzzles: List<DailyPuzzle>, streak: PuzzleStreak,
    lastPlanned: Int?,
  ): List<Reminder> {
    if (puzzles.isEmpty()) return emptyList()
    val zone = calendar.timeZone.toZoneId()
    val date = Instant.ofEpochMilli(Math.round(from * 1000)).atZone(zone).toLocalDate()
    val today = DailyPuzzles.day(from, calendar.timeZone)

    fun reminder(on: Int, streakEnded: Boolean = false): Reminder? {
      if (streak.result(on = on) != null) return null
      // Nine on that day's clock, or where the clocks skip it, the first moment after.
      val time = ZonedDateTime.of(date.plusDays((on - today).toLong()), LocalTime.of(hour, 0), zone).toInstant().toEpochMilli() / 1000.0
      if (time <= from) return null
      val puzzle = puzzles[DailyPuzzles.index(time, calendar.timeZone, count = puzzles.size)]
      return Reminder(
        day = on, time = time, solver = puzzle.solver, goal = puzzle.goal,
        streak = streak.count(on = on), streakEnded = streakEnded,
      )
    }

    streak.lastSolvedDay?.let { lastSolved ->
      // The day that would keep the streak, and the one after, by when it has ended unless that
      // puzzle was solved, which plans these again.
      val reminders = listOfNotNull(reminder(on = lastSolved + 1), reminder(on = lastSolved + 2, streakEnded = true))
      if (reminders.isNotEmpty()) return reminders
    }
    return listOfNotNull(reminder(on = lastPlanned ?: (today + 1)))
  }

  /// Whatever puts a reminder before the player at its time, and takes back the ones planned.
  ///
  /// ANDROID: on the iPhone it is `UNUserNotificationCenter`, which keeps them itself.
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

  /// ANDROID: one `refresh` at a time. The Swift's runs on the main actor and hands them to
  /// the system in a moment; here each waits on the phone's disk, and two at once could leave a
  /// reminder planned by the one that began before the player turned the reminders off.
  private val refreshing = Mutex()

  /// Plans the reminders again, or takes them all away while they are off. Never under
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
        lastPlanned = { defaults.lastPuzzleReminder },
        setLastPlanned = { defaults.lastPuzzleReminder = it },
      )
    }
  }

  /// `refresh`'s work, with what it reads handed in, so that a test can hand in its own: every
  /// reminder still to come is taken back, and while they are on those from `now` are planned.
  suspend fun refresh(
    center: Poster, isEnabled: () -> Boolean, puzzles: suspend () -> List<DailyPuzzle>, streak: () -> PuzzleStreak,
    lastPlanned: () -> Int?, setLastPlanned: (Int?) -> Unit,
    now: Double = System.currentTimeMillis() / 1000.0, calendar: Calendar = Calendar.getInstance(),
  ) {
    val pending = center.pendingIdentifiers()
    center.removePending(withIdentifiers = pending.filter { it.startsWith(identifierPrefix) })
    if (!isEnabled()) {
      // Turned on again, a player without a streak is reminded once more: they asked.
      setLastPlanned(null)
      return
    }
    val shipped = puzzles()
    val reminders = plan(from = now, calendar = calendar, puzzles = shipped, streak = streak(), lastPlanned = lastPlanned())
    reminders.lastOrNull()?.let { setLastPlanned(it.day) }
    for (reminder in reminders) {
      runCatching { center.add(reminder) }
    }
  }

  /// The shipped puzzles, read off the main thread: a year of them took 16 ms of it on an iPhone
  /// 17 (Sawyer, December 2026), each time the app came to the front, and at launch while the
  /// launch animation was beginning.
  private suspend fun shippedPuzzles(): List<DailyPuzzle> = withContext(Dispatchers.Default) { PuzzleSession.shipped() }
}

/// The last day a reminder was planned for since they were turned on, nil if none was.
private var UserDefaults.lastPuzzleReminder: Int?
  get() = string(forKey = SettingsKey.dailyPuzzleReminderLastDay.name)?.toIntOrNull()
  set(newValue) {
    if (newValue == null) removeObject(forKey = SettingsKey.dailyPuzzleReminderLastDay.name)
    else set(newValue.toString(), forKey = SettingsKey.dailyPuzzleReminderLastDay.name)
  }
