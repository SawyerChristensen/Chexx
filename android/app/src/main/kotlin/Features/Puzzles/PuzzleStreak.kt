package com.owlorchard.hexchess

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/// How many days in a row the player has solved the day's puzzle, and how today's went.
///
/// A day counts when the player makes the puzzle's last move themselves; wrong moves on the way
/// don't matter, nor do moves they were shown. Being shown the last move ends the streak, and so
/// does a day with no puzzle solved.
/// Days are `DailyPuzzles.day(for:)`'s: a new one each midnight on the player's clock.
///
/// A value, as the Swift's struct is: `solve(on)`, `reveal(on)` and `forget(day)` change nothing in
/// place and hand back the streak as it then stands (`streak = streak.solve(on = day)`).
@Serializable
data class PuzzleStreak(
  /// The streak as it stood on `lastSolvedDay`.
  private val length: Int = 0,
  private val lastSolvedDay: Int? = null,
  private val lastRevealedDay: Int? = null,
) {
  enum class Result { solved, revealed }

  /// The streak on `day`: still going if the last puzzle solved was that day's or the day
  /// before's, and nothing otherwise.
  fun count(on: Int): Int {
    val lastSolvedDay = lastSolvedDay ?: return 0
    if (on - lastSolvedDay > 1) return 0
    return length
  }

  /// How `day`'s puzzle went, or nil if it is still to do.
  fun result(on: Int): Result? {
    if (lastSolvedDay == on) return Result.solved
    if (lastRevealedDay == on) return Result.revealed
    return null
  }

  /// A day's puzzle counts once, however it went: solving it again after a relaunch, or after
  /// being shown the solution, changes nothing.
  fun solve(on: Int): PuzzleStreak {
    if (result(on = on) != null) return this
    return copy(length = count(on = on) + 1, lastSolvedDay = on)
  }

  fun reveal(on: Int): PuzzleStreak {
    if (result(on = on) != null) return this
    return copy(length = 0, lastRevealedDay = on)
  }

  /// Takes back how `day`'s puzzle went, so that it is to do again. Solved, the streak is what it
  /// was before, and solving it again counts as the first time did; a solution that was shown
  /// ended the streak, and it stays ended. For Debug builds, at launch (`AppComposition`).
  fun forget(day: Int): PuzzleStreak {
    var streak = this
    if (lastSolvedDay == day) {
      val length = length - 1
      streak = streak.copy(length = length, lastSolvedDay = if (length > 0) day - 1 else null)
    }
    if (lastRevealedDay == day) streak = streak.copy(lastRevealedDay = null)
    return streak
  }

  companion object {
    /// As the Swift's `JSONEncoder` writes it: the length always, a day only once there is one.
    internal val json = Json {
      encodeDefaults = true
      explicitNulls = false
      ignoreUnknownKeys = true
    }
  }
}

/// Where a streak is kept between launches.
///
/// ANDROID: the Swift hands a session a `UserDefaults`. Android's is the app's preferences, which
/// only a phone has, so a session is handed this instead: `UserDefaults.standard.streakStore` in
/// the app, a store in memory in a test on this Mac.
interface PuzzleStreakStore {
  var puzzleStreak: PuzzleStreak
}

/// Kept as one value, so a streak and the day it was counted on are never written apart.
var UserDefaults.puzzleStreak: PuzzleStreak
  get() = data(forKey = SettingsKey.puzzleStreak.name)
    ?.let { runCatching { PuzzleStreak.json.decodeFromString(PuzzleStreak.serializer(), it.decodeToString()) }.getOrNull() }
    ?: PuzzleStreak()
  set(newValue) {
    set(PuzzleStreak.json.encodeToString(PuzzleStreak.serializer(), newValue).encodeToByteArray(), forKey = SettingsKey.puzzleStreak.name)
  }

/// These defaults as somewhere to keep the streak (`PuzzleStreakStore`).
val UserDefaults.streakStore: PuzzleStreakStore
  get() {
    val defaults = this
    return object : PuzzleStreakStore {
      override var puzzleStreak: PuzzleStreak
        get() = defaults.puzzleStreak
        set(newValue) {
          defaults.puzzleStreak = newValue
        }
    }
  }
