package com.owlorchard.hexchess

import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/// How hard the CPU tries.
data class CPULevel(
  /// Permanent: appears in saved games.
  val id: String,
  /// Moves ahead, counting each side's.
  val depth: Int,
  val thinkingTime: Duration,
  /// The chance, out of 100, of overlooking any one move.
  val carelessness: Int,
) {
  companion object {
    // Set with `hexchess levels`, so that each gives away half as much as the one before or less.
    // Easy is a little stronger than what 1.x called Extra Hard.
    val easy = CPULevel(id = "easy", depth = 1, thinkingTime = 1.seconds, carelessness = 95)
    val medium = CPULevel(id = "medium", depth = 2, thinkingTime = 1.seconds, carelessness = 85)
    val hard = CPULevel(id = "hard", depth = 3, thinkingTime = 2.seconds, carelessness = 50)
    val extraHard = CPULevel(id = "extraHard", depth = 60, thinkingTime = 2.seconds, carelessness = 0)

    val all = listOf(easy, medium, hard, extraHard)

    fun withID(id: String): CPULevel? = all.firstOrNull { it.id == id }
  }
}
