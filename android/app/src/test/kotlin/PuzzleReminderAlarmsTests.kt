package com.owlorchard.hexchess

import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// What `PuzzleReminders.refresh` asks of whatever keeps the reminders (on a phone, alarms): those
/// planned when they are on, planned again with nothing left over or twice, a day done taken back,
/// one alone without a streak, and all of them taken back when they are turned off.
class PuzzleReminderAlarmsTests {
  /// Keeps what it is handed, as `UNUserNotificationCenter` does on the iPhone.
  private class Center : PuzzleReminders.Poster {
    val pending = mutableListOf<String>()
    val added = mutableListOf<PuzzleReminders.Reminder>()

    override suspend fun pendingIdentifiers(): List<String> = pending.toList()

    override fun removePending(withIdentifiers: List<String>) {
      pending.removeAll(withIdentifiers)
    }

    override suspend fun add(reminder: PuzzleReminders.Reminder) {
      added.add(reminder)
      pending.add(reminder.identifier)
    }
  }

  private val calendar: Calendar = GregorianCalendar(TimeZone.getTimeZone("America/Los_Angeles"))
  private var puzzles: List<DailyPuzzle> = emptyList()
  private val center = Center()
  private var isEnabled = true
  private var streak = PuzzleStreak()
  private var lastPlanned: Int? = null

  @Before
  fun setUp() {
    puzzles = PuzzleSession.shipped(data = PuzzleRemindersTests.shippedFile().readBytes())
    assertFalse(puzzles.isEmpty())
  }

  private fun time(day: Int, hour: Int, minute: Int = 0): Double {
    val date = calendar.clone() as Calendar
    date.clear()
    date.set(2026, Calendar.DECEMBER, day, hour, minute, 0)
    return date.timeInMillis / 1000.0
  }

  private fun day(of: Double): Int = DailyPuzzles.day(of, calendar.timeZone)

  private fun refresh(at: Double) = runBlocking {
    PuzzleReminders.refresh(
      center = center, isEnabled = { isEnabled }, puzzles = { puzzles }, streak = { streak },
      lastPlanned = { lastPlanned }, setLastPlanned = { lastPlanned = it }, now = at, calendar = calendar,
    )
  }

  @Test
  fun testWithAStreakTheNextTwoArePlanned() {
    val now = time(11, 8)
    streak = streak.solve(on = day(of = now) - 1)
    refresh(at = now)
    assertEquals("this morning's first, still to come", listOf(time(11, 9), time(12, 9)), center.added.map { it.time })
    assertEquals((0..1).map { "dailyPuzzle.${day(of = now) + it}" }, center.pending)
  }

  @Test
  fun testPlannedAgainNothingIsLeftOverOrTwice() {
    val now = time(11, 8)
    streak = streak.solve(on = day(of = now) - 1)
    refresh(at = now)
    refresh(at = time(11, 8, 30))
    assertEquals((0..1).map { "dailyPuzzle.${day(of = now) + it}" }, center.pending)

    // The next day, its morning's gone by, and with it the last there is to say.
    refresh(at = time(12, 10))
    assertTrue(center.pending.isEmpty())
  }

  @Test
  fun testADayDoneIsTakenBack() {
    val now = time(11, 7)
    streak = streak.solve(on = day(of = now) - 1)
    refresh(at = now)
    assertTrue(center.pending.contains("dailyPuzzle.${day(of = now)}"))

    streak = streak.solve(on = day(of = now))
    refresh(at = time(11, 7, 30))
    assertEquals("today's puzzle is done", (1..2).map { "dailyPuzzle.${day(of = now) + it}" }, center.pending)
  }

  /// Without a streak one alone, however often the app is opened; turned off and on, one more.
  @Test
  fun testWithoutAStreakOneAloneUntilTurnedOnAgain() {
    val now = time(11, 8)
    refresh(at = now)
    refresh(at = time(12, 8))
    assertEquals(listOf("dailyPuzzle.${day(of = now) + 1}"), center.pending)
    for (day in 12..16) refresh(at = time(day, 10))
    assertTrue("reminded once, and never again", center.pending.isEmpty())

    isEnabled = false
    refresh(at = time(17, 10))
    isEnabled = true
    refresh(at = time(17, 11))
    assertEquals(listOf("dailyPuzzle.${day(of = now) + 7}"), center.pending)
  }

  @Test
  fun testTurnedOffEveryReminderIsTakenBackAndNothingElse() {
    refresh(at = time(11, 8))
    center.pending.add("somethingElse.1")
    val before = center.added.size

    isEnabled = false
    refresh(at = time(11, 8, 5))
    assertEquals(listOf("somethingElse.1"), center.pending)
    assertEquals("none planned while they are off", before, center.added.size)
  }

  @Test
  fun testNoPuzzlesNoReminders() = runBlocking {
    PuzzleReminders.refresh(
      center = center, isEnabled = { true }, puzzles = { emptyList() }, streak = { PuzzleStreak() },
      lastPlanned = { null }, setLastPlanned = {}, now = time(11, 8),
      calendar = calendar,
    )
    assertTrue(center.pending.isEmpty())
  }

  /// An alarm is set by the wall clock, in milliseconds: nine in the morning where the player is.
  @Test
  fun testAnAlarmIsSetForNineOnThePlayersClock() {
    refresh(at = time(11, 8))
    val reminder = center.added.first()
    val alarm = calendar.clone() as Calendar
    alarm.timeInMillis = PuzzleReminderAlarms.milliseconds(time = reminder.time)
    assertEquals(12, alarm.get(Calendar.DAY_OF_MONTH))
    assertEquals(PuzzleReminders.hour, alarm.get(Calendar.HOUR_OF_DAY))
    assertEquals(0, alarm.get(Calendar.MINUTE))
    assertEquals(0, alarm.get(Calendar.MILLISECOND))
  }

  /// Off a phone there is nothing to keep the reminders, and the Puzzles tab offers none.
  @Test
  fun testThereIsNoPosterWithoutAPhone() {
    assertNull(PuzzleReminders.poster)
  }

  // MARK: - The status bar's icon

  /// The king is cut out of the launcher icon's layer: the square round what is drawn.
  @Test
  fun testTheNotificationIconIsCutToWhatIsDrawn() {
    val width = 12
    val height = 10
    val pixels = IntArray(width * height)
    // Drawn from (4, 2) to (6, 7): three wide, six tall.
    for (y in 2..7) for (x in 4..6) pixels[y * width + x] = 0xFFFFFFFF.toInt()
    // Too faint to count.
    pixels[0] = 0x05FFFFFF

    val inked = NotificationIcon.inked(pixels, width = width, height = height)
    assertEquals(listOf(4, 2, 7, 8), inked?.toList())
    assertEquals(NotificationIcon.Box(left = 2, top = 2, side = 6), NotificationIcon.square(round = inked!!, width = width, height = height))
  }

  @Test
  fun testTheSquareStaysInsideThePicture() {
    // Wider than the picture is tall, and against its edge.
    val box = NotificationIcon.square(round = intArrayOf(0, 1, 9, 3), width = 10, height = 6)
    assertEquals(NotificationIcon.Box(left = 1, top = 0, side = 6), box)
    assertNull(NotificationIcon.inked(IntArray(16), width = 4, height = 4))
  }
}
