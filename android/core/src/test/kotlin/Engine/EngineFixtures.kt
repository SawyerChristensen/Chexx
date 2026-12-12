package com.owlorchard.hexchess

import java.io.File
import kotlin.math.abs
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

/// What the CPU's tests use of `Tests/Support` (`RandomGames.swift`, `TestVariants.swift`,
/// `Notation.swift`, `Fixtures.swift`), with the fixtures read from the iOS project where they are.
///
/// ANDROID: under a name of its own, as the formats' tests have theirs (`FormatsFixtures`), so
/// that it stands beside a port of the whole of `Tests/Support` when there is one. A test takes
/// what it uses by name (`import com.owlorchard.hexchess.EngineFixtures.playing`) and then writes
/// `Game(glinski).playing("b1 b2", "c7 c6")` as the Swift's do.
internal object EngineFixtures {
  // MARK: - RandomGames.swift

  /// The games reached by playing random moves, start included: the Swift's `Game.random`.
  fun randomGames(variant: Variant, seed: ULong, plies: Int, visit: (Game) -> Unit) {
    val random = SeededGenerator(seed = seed)
    var game = Game(variant)
    visit(game)
    for (unused in 0 until plies) {
      if (game.outcome != null) return
      val move = game.position.legalMoves().randomElement(using = random) ?: return
      game = game.playing(move).game
      visit(game)
    }
  }

  // MARK: - Notation.swift

  /// A move written as tile names, like "g4 g6" or "g9 g10 queen".
  fun Variant.move(text: String): Move {
    val parts = text.split(" ").filter { it.isNotEmpty() }
    return Move(
      from = board.cell(named = parts[0])!!,
      to = board.cell(named = parts[1])!!,
      promotion = if (parts.size > 2) pieces.first { it.name == parts[2] }.id else null)
  }

  /// Plays moves written like `Variant.move`.
  fun Game.playing(vararg moves: String): Game {
    var game = this
    for (move in moves) game = game.playing(game.variant.move(move)).game
    return game
  }

  // MARK: - TestVariants.swift

  /// Every variant in the app, then games that differ from Gliński's in every way a variant may,
  /// which are not for playing. A variant added to the app is tested with these by itself.
  val testVariants: List<Variant> by lazy { Variant.all + listOf(bishopPawns, large, irregular) }

  /// Pawns that capture like bishops, and never en passant.
  val bishopPawns: Variant by lazy {
    Variant(
      id = Variant.ID("test-bishop-pawns"),
      rulesRevision = 1,
      board = BoardShape.hexagon(side = 6, files = "abcdefghikl"),
      pieces = listOf(
        PieceKind.pawn(
          PawnMovement(
            pushes = listOf(HexVector.up),
            captures = listOf(HexVector.upLeft + HexVector.up, HexVector.upRight + HexVector.up),
            longPushes = PawnMovement.glinski.longPushes, enPassant = false)),
        PieceKind.knight, PieceKind.bishop, PieceKind.rook, PieceKind.queen, PieceKind.king,
      ),
      setup = Variant.glinski.setup,
      promotion = PromotionRule(
        zone = PromotionRule.Zone.endOfFile, choices = listOf(PieceKind.ID.queen, PieceKind.ID.knight)),
      draws = DrawRules(quietMoveLimit = null, repetitionLimit = 2),
      scoring = Scoring(stalemate = 0.5))
  }

  /// A 127-tile board, an invented piece, triple pushes, three-way pawns, and a rotated setup.
  val large: Variant by lazy {
    Variant(
      id = Variant.ID("test-large"),
      rulesRevision = 1,
      board = BoardShape.hexagon(side = 7, files = "abcdefghijklm"),
      pieces = listOf(
        PieceKind.pawn(
          PawnMovement(
            pushes = listOf(HexVector.up, HexVector.upLeft, HexVector.upRight),
            captures = listOf(HexVector.upLeft + HexVector.up, HexVector.upRight + HexVector.up),
            longPushes = mapOf("d2" to 3, "e3" to 2, "f4" to 3, "g5" to 2, "h4" to 3, "i3" to 2, "j2" to 3),
            enPassant = true)),
        PieceKind.knight, PieceKind.bishop, PieceKind.rook, PieceKind.queen, PieceKind.king,
        // Runs forwards only, and jumps three tiles sideways.
        PieceKind(
          id = PieceKind.ID(rawValue = 9), name = "dragon", letter = 'D', value = 6,
          movement = Movement.steps(
            slides = listOf(HexVector.up, HexVector.upLeft + HexVector.up),
            leaps = listOf(HexVector.upRight * 3, HexVector.downLeft * 2))),
      ),
      setup = Setup(
        "Pd2 Pe3 Pf4 Pg5 Ph4 Pi3 Pj2 Kg1 Qf1 Rh1 Rd1 Be1 Bg2 Ni1 Nf2 Dg3 Dh2", black = Mirror.rotated),
      promotion = PromotionRule(
        zone = PromotionRule.Zone.tiles(listOf("a7", "g13", "m7", "g12")),
        choices = listOf(PieceKind.ID.queen, PieceKind.ID.knight)),
      draws = DrawRules.standard,
      scoring = Scoring(stalemate = 0.75))
  }

  /// A board that is not a hexagon.
  val irregular: Variant by lazy {
    Variant(
      id = Variant.ID("test-irregular"),
      rulesRevision = 1,
      board = BoardShape(
        coordinates = BoardShape.hexagon(side = 5, files = "abcdefghi").coordinates.filter {
          abs(it.q) < 4 || it.r + it.q / 2 == 0
        },
        files = "abcdefghi"),
      pieces = listOf(
        PieceKind.pawn(
          PawnMovement(
            pushes = listOf(HexVector.up), captures = listOf(HexVector.upLeft, HexVector.upRight),
            longPushes = mapOf("d2" to 2, "e3" to 3, "f2" to 2), enPassant = true)),
        PieceKind.knight, PieceKind.rook, PieceKind.queen, PieceKind.king),
      setup = Setup("Ke1 Qe2 Rd1 Nf1 Pd2 Pe3 Pf2", black = Mirror.flipped),
      promotion = PromotionRule(zone = PromotionRule.Zone.endOfFile, choices = listOf(PieceKind.ID.queen)),
      draws = DrawRules.standard,
      scoring = Scoring(stalemate = 0.5))
  }

  // MARK: - Fixtures.swift

  /// The repository's root: `hexchess.repo`, or the nearest folder above that holds `Package.swift`.
  val repository: File by lazy {
    System.getProperty("hexchess.repo")?.let(::File)?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }
  }

  /// What 1.x made of a game, recorded by 1.x's own code: here only how it ended and its moves.
  @Serializable
  class V1Game(val hexPgn: List<Int>, val status: String) {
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
    val file = File(repository, "Tests/Support/Fixtures/v1-games.json")
    Json { ignoreUnknownKeys = true }.decodeFromString(ListSerializer(V1Game.serializer()), file.readText())
  }
}
