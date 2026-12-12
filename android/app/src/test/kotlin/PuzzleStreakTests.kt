package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/// Days in a row the daily puzzle was solved: one more each day it is, nothing after a day missed
/// or a solution shown, and a day counted once however often its puzzle is opened.
class PuzzleStreakTests {
  private fun solved(vararg days: Int): PuzzleStreak {
    var streak = PuzzleStreak()
    for (day in days) streak = streak.solve(on = day)
    return streak
  }

  @Test
  fun testEachDaySolvedInARowAddsOne() {
    val streak = solved(1, 2, 3)
    assertEquals(3, streak.count(on = 3))
    assertEquals(PuzzleStreak.Result.solved, streak.result(on = 3))
  }

  /// The next day, the streak is still there until that day's puzzle is solved or missed.
  @Test
  fun testTheStreakWaitsADayForTheNextPuzzle() {
    val streak = solved(1, 2, 3)
    assertEquals(3, streak.count(on = 4))
    assertNull(streak.result(on = 4))
    assertEquals("day 4 was missed", 0, streak.count(on = 5))
  }

  @Test
  fun testAMissedDayStartsItAgain() {
    assertEquals(1, solved(1, 2, 4).count(on = 4))
  }

  @Test
  fun testShowingTheSolutionEndsIt() {
    var streak = solved(1, 2)
    streak = streak.reveal(on = 3)
    assertEquals(0, streak.count(on = 3))
    assertEquals(PuzzleStreak.Result.revealed, streak.result(on = 3))
    streak = streak.solve(on = 4)
    assertEquals(1, streak.count(on = 4))
  }

  @Test
  fun testADayCountsOnce() {
    var streak = solved(1, 1)
    assertEquals(1, streak.count(on = 1))
    streak = streak.reveal(on = 1)
    assertEquals("solved first, so solved", PuzzleStreak.Result.solved, streak.result(on = 1))
    assertEquals(1, streak.count(on = 1))

    streak = streak.reveal(on = 2)
    streak = streak.solve(on = 2)
    assertEquals("seen first, so seen", PuzzleStreak.Result.revealed, streak.result(on = 2))
    assertEquals(0, streak.count(on = 2))
  }

  /// A Debug build forgets today's puzzle at launch: to do again, and solving it again leaves the
  /// streak where solving it the first time did.
  @Test
  fun testForgettingADayPutsItsPuzzleBack() {
    var streak = solved(1, 2, 3)
    streak = streak.forget(3)
    assertNull(streak.result(on = 3))
    assertEquals("the streak as it was before day 3", 2, streak.count(on = 3))
    streak = streak.solve(on = 3)
    assertEquals(solved(1, 2, 3), streak)

    var first = solved(5)
    first = first.forget(5)
    assertEquals(0, first.count(on = 5))
    assertNull(first.result(on = 5))

    var shown = solved(1, 2)
    shown = shown.reveal(on = 3)
    shown = shown.forget(3)
    assertNull(shown.result(on = 3))
    assertEquals("a solution shown ended the streak for good", 0, shown.count(on = 3))

    var untouched = solved(1, 2)
    untouched = untouched.forget(3)
    assertEquals("a day still to do is left alone", solved(1, 2), untouched)
  }

  @Test
  fun testANewPlayerHasNone() {
    assertEquals(0, PuzzleStreak().count(on = 100))
    assertNull(PuzzleStreak().result(on = 100))
  }

  /// ANDROID: `UserDefaults` is the app's preferences, which only a phone has: here, what it
  /// keeps is checked, the one value it is written as and read back from.
  @Test
  fun testItIsKeptAsOneValue() {
    val json = PuzzleStreak.json
    assertEquals("""{"length":0}""", json.encodeToString(PuzzleStreak.serializer(), PuzzleStreak()))

    val kept = json.encodeToString(PuzzleStreak.serializer(), solved(7, 8))
    assertEquals("""{"length":2,"lastSolvedDay":8}""", kept)
    val read = json.decodeFromString(PuzzleStreak.serializer(), kept)
    assertEquals(solved(7, 8), read)
    assertEquals(2, read.count(on = 9))
  }
}
