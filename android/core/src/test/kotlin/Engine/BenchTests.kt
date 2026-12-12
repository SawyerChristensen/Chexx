package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Test

/// `hexchess bench` (`HexChessKit/CommandLine/Bench.swift`): the same positions and limits every
/// time, so a change in the node count is a change in the search. Here the counts are the
/// Swift's, measured with `swift run -c release hexchess bench --depth N` on 11 December 2026:
/// the same node count means the same play, so an Android phone plays what an iPhone plays.
///
/// If a count differs, the port differs: find where. Don't update the numbers unless the Swift's
/// have changed, and then by running the Swift again.
class BenchTests {
  /// What the Swift found at a depth: each position's score and how many nodes it took.
  private class Expected(val depth: Int, val scores: List<Int>, val nodes: List<Long>)

  private val swift = listOf(
    Expected(
      depth = 1, scores = listOf(32, 32, -18, 172, -894, -62, 990, -224),
      nodes = listOf(110, 128, 258, 231, 172, 767, 2_238, 295)),
    Expected(
      depth = 2, scores = listOf(0, 8, -24, 172, -912, -62, 990, -224),
      nodes = listOf(468, 846, 1_732, 1_252, 3_205, 1_365, 2_915, 780)),
    Expected(
      depth = 3, scores = listOf(24, 32, -18, 172, -904, -42, 980, -224),
      nodes = listOf(6_577, 8_646, 10_468, 14_062, 14_653, 7_493, 14_285, 2_881)),
    Expected(
      depth = 4, scores = listOf(10, 16, -26, 180, -904, -70, 996, -224),
      nodes = listOf(19_015, 18_628, 22_842, 26_632, 58_684, 24_853, 24_672, 11_759)),
    Expected(
      depth = 5, scores = listOf(18, 22, -16, 188, -904, -62, 1_002, -224),
      nodes = listOf(143_638, 134_586, 112_431, 76_630, 194_817, 55_353, 63_685, 32_171)),
    Expected(
      depth = 6, scores = listOf(10, 22, -20, 164, -904, -86, 994, -200),
      nodes = listOf(504_080, 388_054, 293_435, 583_499, 489_210, 251_626, 247_158, 91_343)),
    Expected(
      depth = 7, scores = listOf(16, 16, -22, 164, -910, -58, 996, -218),
      nodes = listOf(1_305_739, 1_849_186, 889_599, 1_186_240, 1_556_402, 490_181, 564_268, 231_775)),
    // The command's own depth: 23,754,928 nodes in all.
    Expected(
      depth = 8, scores = listOf(12, 14, -20, 140, -912, -76, 994, -216),
      nodes = listOf(3_955_208, 6_339_633, 2_595_917, 4_465_050, 3_516_891, 1_118_101, 1_242_041, 522_087)),
  )

  /// The shallow passes say where a difference begins, and take no time.
  @Test fun theShallowSearchesCountTheSwiftsNodes() {
    for (expected in swift.filter { it.depth <= 5 }) check(expected)
  }

  @Test fun theDeepSearchesCountTheSwiftsNodes() {
    for (expected in swift.filter { it.depth in 6..deepest }) check(expected)
  }

  private fun check(expected: Expected) {
    for ((index, game) in positions().withIndex()) {
      val random = SeededGenerator(seed = 1uL)
      val search = Search(Variant.glinski)
      val limits = Search.Limits()
      limits.depth = expected.depth
      val result = search.run(game, limits, using = random)!!
      val found = "score ${result.score}, ${result.nodes} nodes"
      val wanted = "score ${expected.scores[index]}, ${expected.nodes[index]} nodes"
      assertEquals("position $index at depth ${expected.depth}", wanted, found)
    }
  }

  private fun positions(): List<Game> = (0 until 8).map { index ->
    val random = SeededGenerator(seed = index.toULong())
    var game = Game(Variant.glinski)
    for (unused in 0 until index * 8) {
      if (game.outcome != null) break
      val move = game.position.legalMoves().randomElement(using = random) ?: break
      game = try {
        game.playing(move).game
      } catch (_: Game.IllegalMove) {
        break
      }
    }
    game
  }

  private companion object {
    /// The deepest searched here: 8 is the command's own depth, some ten seconds on the JVM.
    /// `HEXCHESS_BENCH_DEPTH=6` in the environment for a quicker run.
    val deepest: Int = System.getenv("HEXCHESS_BENCH_DEPTH")?.toIntOrNull() ?: 8
  }
}
