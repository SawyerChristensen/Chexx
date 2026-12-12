package com.owlorchard.hexchess

import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.TimeZone
import kotlin.math.floor
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

/// A position and the line that wins from it, as `hexchess puzzles` finds them. The app ships a
/// year of them, each a forced mate in two moves or three, and sets one a day.
///
/// `DailyPuzzle(start = …, solution = …, goal = …)` is nil where the Swift's `init?` is.
class DailyPuzzle private constructor(
  /// Where it starts, with no moves before it.
  val start: Game,
  /// The solver's moves, with the defender's replies between them.
  val solution: List<Move>,
  val goal: Goal,
) {
  enum class Goal(val rawValue: String) {
    mate("mate"),

    /// Win a piece or more. 2.0's first puzzles; none is shipped now.
    material("material");

    companion object {
      fun fromRaw(rawValue: String): Goal? = entries.firstOrNull { it.rawValue == rawValue }
    }
  }

  val variant: Variant get() = start.variant

  /// The side the player takes.
  val solver: Side get() = start.sideToMove

  /// How many moves the player makes: two for a mate in two.
  val solverMoves: Int get() = (solution.size + 1) / 2

  companion object {
    /// Nil unless the solution can be played from the start, ends on the solver's move, and, for
    /// a mate, ends in checkmate.
    operator fun invoke(start: Game, solution: List<Move>, goal: Goal): DailyPuzzle? {
      if (start.outcome != null || solution.size % 2 != 1) return null
      var game = start
      for (move in solution) {
        game = try {
          game.playing(move).game
        } catch (_: Game.IllegalMove) {
          return null
        }
      }
      if (goal == Goal.mate && game.outcome != Outcome.checkmate(winner = start.sideToMove)) return null
      return DailyPuzzle(start, solution, goal)
    }
  }
}

/// The file the miner writes: a list of puzzles, each a variant, its pieces as a `Setup` writes
/// them, the side to move, and the solution as `MoveText`.
///
/// A `Date` is seconds since 1970, and the Swift's labels `for` and `in` are written in backticks:
/// ``DailyPuzzles.day(`for` = now)``, or without names, `DailyPuzzles.day(now)`.
object DailyPuzzles {
  private val json = Json { ignoreUnknownKeys = true }

  /// Puzzles that cannot be set up (an unknown variant, a piece off the board, a solution that is
  /// not legal) are left out.
  fun puzzles(from: ByteArray): List<DailyPuzzle> {
    val records = try {
      json.decodeFromString(ListSerializer(Record.serializer()), String(from, Charsets.UTF_8))
    } catch (_: Exception) {
      throw FormatError.notAPuzzleFile
    }
    return records.mapNotNull { it.puzzle }
  }

  /// Which puzzle to set on a day: the next one each day, going round again after the last. The
  /// same for everyone whose clock shows the same date, wherever and whatever their calendar.
  fun index(`for`: Double, `in`: TimeZone = TimeZone.getDefault(), count: Int): Int {
    if (count <= 0) return 0
    val days = day(`for`, `in`)
    return (days % count + count) % count
  }

  /// The date `date` shows on a clock in `timeZone`, counted in days from 1 January 2026: one
  /// more each midnight there, the day a new puzzle is set.
  fun day(`for`: Double, `in`: TimeZone = TimeZone.getDefault()): Int {
    val date = `for`
    val timeZone = `in`
    val today = Instant.ofEpochSecond(floor(date).toLong()).atZone(timeZone.toZoneId()).toLocalDate()
    return ChronoUnit.DAYS.between(LocalDate.of(2026, 1, 1), today).toInt()
  }

  @Serializable
  private class Record(
    val variant: String,
    val position: Pieces,
    val sideToMove: String,
    val goal: String,
    val solutionMoves: List<String>,
  ) {
    @Serializable
    class Pieces(val white: String, val black: String)

    val puzzle: DailyPuzzle?
      get() {
        val variant = Variant.withID(Variant.ID(rawValue = variant)) ?: return null
        val side = when (sideToMove) {
          "white" -> Side.white
          "black" -> Side.black
          else -> return null
        }
        val goal = DailyPuzzle.Goal.fromRaw(goal) ?: return null
        if (!isSetup(position.white, variant) || !isSetup(position.black, variant)) return null
        val solution = solutionMoves.mapNotNull {
          try {
            MoveText.move(from = it, `in` = variant)
          } catch (_: FormatError) {
            null
          }
        }
        if (solution.size != solutionMoves.size) return null
        val start = Position(variant, white = position.white, black = position.black, sideToMove = side)
        return DailyPuzzle(start = Game(variant, from = start), solution = solution, goal = goal)
      }

    companion object {
      /// Whether `Position` can read a side's pieces, which it would stop the app over: each word
      /// a piece's letter and a tile, and one king.
      fun isSetup(text: String, variant: Variant): Boolean {
        var royals = 0
        for (word in text.split(" ").filter { it.isNotEmpty() }) {
          val kind = variant.pieces.firstOrNull { it.letter == word.first() } ?: return false
          if (variant.board.cell(named = word.drop(1)) == null) return false
          if (kind.isRoyal) royals += 1
        }
        return royals == 1
      }
    }
  }
}
