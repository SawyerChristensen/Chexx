package com.owlorchard.hexchess

import java.io.File
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/// What 1.x made of 200 games, recorded by 1.x's own code.
@Serializable
data class V1Game(
  val hexPgn: List<Int>,
  val notation: List<String>,
  /// 91 characters in cell order: "." or a piece letter, upper case for White.
  val board: String,
  val sideToMove: String,
  val status: String,
  val winner: String? = null,
  /// White, then Black.
  val promotions: List<Int>,
  val timesInCheck: List<Int>,
  val visitedTiles: Int,
  val halfmoveClock: Int,
  val openings: List<String>,
  val earnedDuring: List<Earned>,
  val earnedAtEnd: List<String>,
) {
  @Serializable
  data class Earned(val ply: Int, val earned: List<String>)
}

/// ANDROID: the fixtures are the iOS project's own, read where they are (PORTING.md §2).
/// `repository` is its root, for a test that reads something else of it.
object Fixtures {
  private val json = Json { ignoreUnknownKeys = true }

  /// The system property `hexchess.repo`, else the first folder up from here that holds
  /// `Package.swift`.
  val repository: File by lazy {
    System.getProperty("hexchess.repo")?.let { File(it) }?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }
  }

  val v1Games: List<V1Game> by lazy { json.decodeFromString<List<V1Game>>(text("v1-games.json")) }

  fun data(path: String): ByteArray = File(repository, "Tests/Support/Fixtures/$path").readBytes()

  fun text(path: String): String = data(path).toString(Charsets.UTF_8)
}

/// The moves: a variant byte, then a from byte and a to byte for each move, where a promotion
/// adds 91 to 94 to the to byte. White promotes on the last tile of a file, Black on the first.
val V1Game.moves: List<Move>
  get() {
    val pieces = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)
    val ends = listOf(
      listOf(5, 12, 20, 29, 39, 50, 60, 69, 77, 84, 90), listOf(0, 6, 13, 21, 30, 40, 51, 61, 70, 78, 85),
    )
    return (1 until hexPgn.size - 1 step 2).map { index ->
      val from = Cell(index = hexPgn[index])
      val to = hexPgn[index + 1]
      if (to < 91) return@map Move(from = from, to = Cell(index = to))
      val choice = (0 until 4).first { ends[index / 2 % 2].contains(to - 91 - it) }
      Move(from = from, to = Cell(index = to - 91 - choice), promotion = pieces[choice])
    }
  }
