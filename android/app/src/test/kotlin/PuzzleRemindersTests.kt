package com.owlorchard.hexchess

import java.io.File
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Before
import org.junit.Test

/// The week of morning reminders: one a day at nine, none that has passed or whose puzzle is done,
/// each about its own day's puzzle, and the streak named only on a day it is still going.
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

  private fun plan(at: Double, streak: PuzzleStreak = PuzzleStreak()): List<PuzzleReminders.Reminder> =
    PuzzleReminders.plan(from = at, calendar = calendar, puzzles = puzzles, streak = streak)

  private fun day(of: Double): Int = DailyPuzzles.day(of, calendar.timeZone)

  @Test
  fun testOneEachMorningForAWeek() {
    val now = time(4, 8)
    val reminders = plan(at = now)
    assertEquals(7, reminders.size)
    assertEquals("this morning's, still to come", time(4, 9), reminders.first().time, 0.0)
    assertEquals(time(10, 9), reminders.last().time, 0.0)
    assertEquals((day(of = now) until day(of = now) + 7).toList(), reminders.map { it.day })
    for (reminder in reminders) {
      val puzzle = puzzles[DailyPuzzles.index(reminder.time, calendar.timeZone, count = puzzles.size)]
      assertEquals(puzzle.solver, reminder.solver)
      assertEquals(puzzle.goal, reminder.goal)
    }
  }

  @Test
  fun testNoneForAMorningThatHasPassed() {
    val reminders = plan(at = time(4, 10))
    assertEquals(time(5, 9), reminders.first().time, 0.0)
    assertEquals(6, reminders.size)
  }

  @Test
  fun testNoneForADayAlreadyDone() {
    val now = time(4, 7)
    val streak = PuzzleStreak().reveal(on = day(of = now))
    assertEquals(time(5, 9), plan(at = now, streak = streak).first().time, 0.0)
  }

  /// Solved today: tomorrow's reminder is about keeping the streak, and the days after, when it
  /// will have ended if tomorrow's is missed, are not.
  @Test
  fun testTomorrowsNamesTheStreak() {
    val now = time(4, 20)
    val today = day(of = now)
    var streak = PuzzleStreak()
    for (day in today - 2..today) streak = streak.solve(on = day)

    val reminders = plan(at = now, streak = streak)
    assertEquals(listOf(3, 0, 0, 0, 0, 0), reminders.map { it.streak })
    assertEquals("Keep your 3-day streak going", reminders[0].title)
    assertEquals("Your daily puzzle is ready", reminders[1].title)
  }

  /// Solved yesterday and not yet today: this morning's is about the streak.
  @Test
  fun testThisMorningsNamesYesterdaysStreak() {
    val now = time(4, 7)
    val streak = PuzzleStreak().solve(on = day(of = now) - 2).solve(on = day(of = now) - 1)
    assertEquals(listOf(2, 0), plan(at = now, streak = streak).take(2).map { it.streak })
  }

  @Test
  fun testTheTextSaysWhoseMoveAndWhatToFind() {
    val reminder = PuzzleReminders.Reminder(day = 0, time = 0.0, solver = Side.black, goal = DailyPuzzle.Goal.mate, streak = 0)
    assertEquals("Black to move. Can you find the checkmate?", reminder.body)
    val other = PuzzleReminders.Reminder(day = 0, time = 0.0, solver = Side.white, goal = DailyPuzzle.Goal.material, streak = 1)
    assertEquals("White to move. Can you win material?", other.body)
    assertEquals("one day is not a streak to keep yet", "Your daily puzzle is ready", other.title)
  }

  @Test
  fun testNoneWithoutPuzzles() {
    assertEquals(
      emptyList<PuzzleReminders.Reminder>(),
      PuzzleReminders.plan(from = time(4, 8), calendar = calendar, puzzles = emptyList(), streak = PuzzleStreak()),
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
