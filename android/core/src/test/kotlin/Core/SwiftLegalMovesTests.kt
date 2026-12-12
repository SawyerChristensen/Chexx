package com.owlorchard.hexchess

import java.io.File
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/// ANDROID: no Swift original. The rules port against Swift's: 200 random games played by
/// `hexchess legal` (`HexChessKit/CommandLine/Legal.swift`), each position with a count and a
/// hash of its legal moves, in `Backend/cloudflare/test/fixtures/glinski-legal.jsonl`. The server's
/// port is held to the same file (`Backend/cloudflare/test/unit/fuzz.test.ts`). The port must
/// list the same moves everywhere, and, given Swift's seed, must pick the same ones: that is
/// `SeededGenerator` and `randomElement(using:)` drawing what Swift's draw, and the moves listed
/// in Swift's order.
class SwiftLegalMovesTests {
  @Serializable
  private class Played(val moves: List<Int>, val outcome: String, val positions: List<String>)

  private val games: List<Played> by lazy {
    File(Fixtures.repository, "Backend/cloudflare/test/fixtures/glinski-legal.jsonl").readLines()
      .filter { it.isNotBlank() }
      .map { Json.decodeFromString(Played.serializer(), it) }
  }

  @Test fun hasGamesToCheck() {
    assertTrue(games.size >= 100)
  }

  @Test fun listsSwiftsLegalMovesInEveryPosition() {
    for ((index, played) in games.withIndex()) {
      var game = Game(Variant.glinski)
      val plies = played.moves.size / 2
      for (ply in 0..plies) {
        val listed = summary(game.position.legalMoves(), hashed = played.positions[ply].contains(":"))
        assertEquals("game $index, ply $ply", played.positions[ply], listed)
        if (ply < plies) game = game.playing(move(played.moves[ply * 2], played.moves[ply * 2 + 1], game.sideToMove)).game
      }
      assertEquals("game $index", played.outcome, ending(game.outcome))
    }
  }

  /// `hexchess legal --games 200 --plies 300 --seed 1`, as `Backend/cloudflare/scripts/fixtures.sh`
  /// runs it.
  @Test fun playsSwiftsGamesFromSwiftsSeed() {
    val random = SeededGenerator(seed = 1uL)
    for ((index, played) in games.withIndex()) {
      var game = Game(Variant.glinski)
      var plies = 0
      val numbers = ArrayList<Int>()
      while (true) {
        val moves = game.position.legalMoves()
        if (game.outcome != null || plies >= 300) break
        val move = moves.randomElement(using = random) ?: break
        numbers.addAll(numbers(move))
        game = game.playing(move).game
        plies += 1
      }
      assertEquals("game $index", played.moves, numbers)
    }
  }

  // MARK: - As Legal.swift writes them

  /// "count:hash" of the sorted "from,to" pairs, or the pairs themselves.
  private fun summary(moves: List<Move>, hashed: Boolean): String {
    val text = moves.map { numbers(it) }
      .sortedWith(compareBy({ it[0] }, { it[1] }))
      .joinToString(" ") { "${it[0]},${it[1]}" }
    return if (hashed) "${moves.size}:${fnv1a(text)}" else text
  }

  /// A move's two `hexPgn` numbers: from and to, a promotion adding 91 to 94 to the second.
  private fun numbers(move: Move): List<Int> {
    val choice = move.promotion?.let { promotions.indexOf(it) }
    return listOf(move.from.index, move.to.index + (if (choice == null) 0 else 91 + choice))
  }

  /// The numbers for different pieces overlap, but only one of them names a tile this side can
  /// promote on.
  private fun move(from: Int, to: Int, side: Side): Move {
    if (to < 91) return Move(from = Cell(index = from), to = Cell(index = to))
    val board = Variant.glinski.board
    val ahead = if (side == Side.white) HexVector.up else HexVector.down
    for ((choice, kind) in promotions.withIndex()) {
      val tile = to - 91 - choice
      if (tile < 0 || tile >= board.cellCount) continue
      val cell = Cell(index = tile)
      if (board.cell(at = board.coordinate(of = cell) + ahead) == null) {
        return Move(from = Cell(index = from), to = cell, promotion = kind)
      }
    }
    error("unreadable move $from $to")
  }

  private val promotions = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)

  private fun ending(outcome: Outcome?): String = when (outcome) {
    null -> "none"
    is Outcome.checkmate -> "checkmate ${outcome.winner.rawValue}"
    is Outcome.stalemate -> "stalemate ${outcome.by.rawValue}"
    Outcome.repetition -> "repetition"
    Outcome.quietMoveLimit -> "quietMoveLimit"
    is Outcome.resignation -> "resignation ${outcome.winner.rawValue}"
    Outcome.agreement -> "agreement"
  }

  /// 32-bit FNV-1a over the text's UTF-8, as eight hex digits.
  private fun fnv1a(text: String): String {
    var hash = 0x811C_9DC5u
    for (byte in text.toByteArray(Charsets.UTF_8)) {
      hash = hash xor (byte.toUInt() and 0xFFu)
      hash *= 0x0100_0193u
    }
    return hash.toString(16).padStart(8, '0')
  }
}
