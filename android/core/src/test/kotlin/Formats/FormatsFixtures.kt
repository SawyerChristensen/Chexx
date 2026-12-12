package com.owlorchard.hexchess

import java.io.File
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

/// What the formats' tests read of `Tests/Support` (`Fixtures.swift`, `Notation.swift`), from the
/// iOS project where it is: what 1.x made of 200 games, recorded by 1.x's own code.
///
/// ANDROID: under a name of its own, so that it stands beside a port of the whole of
/// `Tests/Support` when there is one. A test here takes `move` by name
/// (`import com.owlorchard.hexchess.FormatsFixtures.move`) and writes `Variant.glinski.move("e4 e5")`
/// as the Swift's do.
internal object FormatsFixtures {
  /// The repository's root: `hexchess.repo`, or the nearest folder above that holds `Package.swift`.
  val repository: File by lazy {
    System.getProperty("hexchess.repo")?.let(::File)?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }
  }

  fun data(path: String): ByteArray = File(repository, "Tests/Support/Fixtures/$path").readBytes()

  @Serializable
  class V1Game(
    val hexPgn: List<Int>,
    /// White, then Black.
    val timesInCheck: List<Int>,
    val visitedTiles: Int,
    val halfmoveClock: Int,
  ) {
    /// The moves: a variant byte, then a from byte and a to byte for each move, where a promotion
    /// adds 91 to 94 to the to byte. White promotes on the last tile of a file, Black on the first.
    val moves: List<Move>
      get() {
        val pieces = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)
        val ends = listOf(
          listOf(5, 12, 20, 29, 39, 50, 60, 69, 77, 84, 90), listOf(0, 6, 13, 21, 30, 40, 51, 61, 70, 78, 85))
        return (1 until hexPgn.size - 1 step 2).map { index ->
          val from = Cell(index = hexPgn[index])
          val to = hexPgn[index + 1]
          if (to < 91) return@map Move(from = from, to = Cell(index = to))
          val choice = (0 until 4).first { ends[index / 2 % 2].contains(to - 91 - it) }
          Move(from = from, to = Cell(index = to - 91 - choice), promotion = pieces[choice])
        }
      }
  }

  val v1Games: List<V1Game> by lazy {
    Json { ignoreUnknownKeys = true }
      .decodeFromString(ListSerializer(V1Game.serializer()), String(data("v1-games.json"), Charsets.UTF_8))
  }

  /// A move written as tile names, like "g4 g6" or "g9 g10 queen".
  fun Variant.move(text: String): Move {
    val parts = text.split(" ").filter { it.isNotEmpty() }
    return Move(
      from = board.cell(named = parts[0])!!,
      to = board.cell(named = parts[1])!!,
      promotion = if (parts.size > 2) pieces.first { it.name == parts[2] }.id else null)
  }
}
