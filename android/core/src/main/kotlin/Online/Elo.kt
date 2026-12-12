package com.owlorchard.hexchess

import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.pow

/// Ratings, worked out as 1.x works them out, since a 1.x player and a 2.0 player each write their
/// own after a game they played together. Plain arithmetic, so on no thread of its own: a test's
/// default argument may name `start`.
object Elo {
  /// A new player's rating, and the one assumed when a rating cannot be read.
  const val start = 1000

  /// How far one game can move a rating.
  const val kFactor = 32.0

  /// A player's rating after one game.
  ///
  /// - `rating`: theirs as the game began.
  /// - `against`: the opponent's as the game began.
  /// - `scoring`: 1 for a win, 0.75 for stalemating the opponent, 0.5 for a draw, 0.25 for being
  ///   stalemated, 0 for a loss.
  fun rating(rating: Int, against: Int, scoring: Double): Int {
    val expected = 1 / (1 + 10.0.pow((against - rating).toDouble() / 400))
    // Swift's `.rounded()`: a half goes away from zero.
    val exact = rating.toDouble() + kFactor * (scoring - expected)
    return (if (exact < 0) ceil(exact - 0.5) else floor(exact + 0.5)).toInt()
  }
}
