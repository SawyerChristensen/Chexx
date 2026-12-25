package com.owlorchard.hexchess

import java.io.File
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Before
import org.junit.Test

/// The morning reminders, at nine: every day of a streak, once more the day after it ended, and once
/// for a player without one; none that has passed or whose puzzle is done.
class PuzzleRemindersTests {
  private val calendar: Calendar = GregorianCalendar(TimeZone.getTimeZone("Europe/Amsterdam"))
  private var puzzles: List<DailyPuzzle> = emptyList()

  @Before
  fun setUp() {
    puzzles = PuzzleSession.shipped(data = shippedFile().readBytes())
    assertFalse(puzzles.isEmpty())
  }

  private fun time(day: Int, hour: Int): Double {
    val date = calendar.clone() as Calendar
    date.clear()
    date.set(2026, Calendar.DECEMBER, day, hour, 0, 0)
    return date.timeInMillis / 1000.0
  }

  private fun plan(at: Double, streak: PuzzleStreak = PuzzleStreak(), lastPlanned: Int? = null): List<PuzzleReminders.Reminder> =
    PuzzleReminders.plan(from = at, calendar = calendar, puzzles = puzzles, streak = streak, lastPlanned = lastPlanned)

  private val none = emptyList<PuzzleReminders.Reminder>()

  private fun day(of: Double): Int = DailyPuzzles.day(of, calendar.timeZone)

  /// Never a streak: the day after, and then never again, however often the app is opened.
  @Test
  fun testWithoutAStreakOnceTheDayAfter() {
    val now = time(4, 8)
    val reminders = plan(at = now)
    assertEquals(listOf(time(5, 9)), reminders.map { it.time })
    val reminder = reminders.first()
    assertEquals(day(of = now) + 1, reminder.day)
    assertFalse("there was no streak to end", reminder.streakEnded)
    val puzzle = puzzles[DailyPuzzles.index(reminder.time, calendar.timeZone, count = puzzles.size)]
    assertEquals(puzzle.solver, reminder.solver)
    assertEquals(puzzle.goal, reminder.goal)

    assertEquals("still to come: the same one", reminders, plan(at = time(5, 8), lastPlanned = reminder.day))
    assertEquals(none, plan(at = time(5, 10), lastPlanned = reminder.day))
    assertEquals(none, plan(at = time(20, 8), lastPlanned = reminder.day))
  }

  @Test
  fun testNoneForADayAlreadyDone() {
    val now = time(4, 7)
    val streak = PuzzleStreak().reveal(on = day(of = now))
    assertEquals(none, plan(at = now, streak = streak, lastPlanned = day(of = now)))
  }

  /// Solved today: tomorrow's is about keeping the streak, and the day after's, if tomorrow's
  /// puzzle is missed, about starting another. Then no more.
  @Test
  fun testAStreakToKeepThenAnotherToStart() {
    val now = time(4, 20)
    val today = day(of = now)
    var streak = PuzzleStreak()
    for (day in today - 2..today) streak = streak.solve(on = day)

    val reminders = plan(at = now, streak = streak)
    assertEquals(listOf(time(5, 9), time(6, 9)), reminders.map { it.time })
    assertEquals(listOf(3, 0), reminders.map { it.streak })
    assertEquals(listOf(false, true), reminders.map { it.streakEnded })
    assertEquals("Keep your 3-day streak going!", reminders[0].title)
    assertEquals("Your daily puzzle is ready!", reminders[1].title)
    assertEquals("Solve it to start another streak.", reminders[1].body)

    assertEquals(listOf(reminders[1]), plan(at = time(5, 10), streak = streak, lastPlanned = today + 2))
    assertEquals(none, plan(at = time(6, 10), streak = streak, lastPlanned = today + 2))
    assertEquals(none, plan(at = time(15, 8), streak = streak, lastPlanned = today + 2))
  }

  /// Solved yesterday and not yet today: this morning's is about the streak.
  @Test
  fun testThisMorningsNamesYesterdaysStreak() {
    val now = time(4, 7)
    val streak = PuzzleStreak().solve(on = day(of = now) - 2).solve(on = day(of = now) - 1)
    val reminders = plan(at = now, streak = streak)
    assertEquals(listOf(time(4, 9), time(5, 9)), reminders.map { it.time })
    assertEquals(listOf(2, 0), reminders.map { it.streak })
  }

  /// Shown today's answer, which ends the streak at once: tomorrow's asks for another.
  @Test
  fun testAStreakEndedByBeingShownTheAnswer() {
    val now = time(4, 12)
    val streak = PuzzleStreak().solve(on = day(of = now) - 1).reveal(on = day(of = now))
    val reminders = plan(at = now, streak = streak)
    assertEquals(listOf(time(5, 9)), reminders.map { it.time })
    assertEquals(listOf(true), reminders.map { it.streakEnded })
  }

  /// Reminded for the last time, then a puzzle solved: there is a streak to keep again.
  @Test
  fun testSolvingAgainBringsThemBack() {
    val now = time(20, 12)
    val today = day(of = now)
    val ended = PuzzleStreak().solve(on = today - 10)
    assertEquals(none, plan(at = now, streak = ended, lastPlanned = today - 8))
    val begun = ended.solve(on = today)
    assertEquals(listOf(time(21, 9), time(22, 9)), plan(at = now, streak = begun, lastPlanned = today - 8).map { it.time })
  }

  /// Turned on long after a streak ended (so none planned since): once, as for anyone without one.
  @Test
  fun testTurnedOnLongAfterAStreak() {
    val now = time(20, 12)
    val reminders = plan(at = now, streak = PuzzleStreak().solve(on = day(of = now) - 10))
    assertEquals(listOf(time(21, 9)), reminders.map { it.time })
    assertEquals(listOf(false), reminders.map { it.streakEnded })
  }

  @Test
  fun testTheTextSaysWhoseMoveAndWhatToFind() {
    val reminder = PuzzleReminders.Reminder(day = 0, time = 0.0, solver = Side.black, goal = DailyPuzzle.Goal.mate, streak = 0)
    assertEquals("Black to move. Can you find the checkmate?", reminder.body)
    val other = PuzzleReminders.Reminder(day = 0, time = 0.0, solver = Side.white, goal = DailyPuzzle.Goal.material, streak = 1)
    assertEquals("White to move. Can you win material?", other.body)
    assertEquals("one day is not a streak to keep yet", "Your daily puzzle is ready!", other.title)
  }

  @Test
  fun testNoneWithoutPuzzles() {
    assertEquals(
      emptyList<PuzzleReminders.Reminder>(),
      PuzzleReminders.plan(from = time(4, 8), calendar = calendar, puzzles = emptyList(), streak = PuzzleStreak(), lastPlanned = null),
    )
  }

  companion object {
    /// The puzzles' file in the iOS project, which is `hexchess.repo` where the build names it,
    /// else the folder over this one that holds `Package.swift`, else the one a workspace's
    /// `gradle.properties` names.
    fun shippedFile(): File {
      val inRepository = "HexChess/Features/Puzzles/DailyPuzzles.json"
      System.getProperty("hexchess.repo")?.let { return File(it, inRepository) }
      var folder: File? = File("").absoluteFile
      while (folder != null) {
        if (File(folder, "Package.swift").exists()) return File(folder, inRepository)
        val named = File(folder, "gradle.properties").takeIf { it.exists() }?.readLines()
          ?.firstOrNull { it.startsWith("appleRepo=") }?.substringAfter("=")
        if (named != null) return File(named, inRepository)
        folder = folder.parentFile
      }
      error("The iOS project was not found over ${File("").absolutePath}")
    }
  }
}
