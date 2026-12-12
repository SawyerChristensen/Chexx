package com.owlorchard.hexchess

/// A game: its board, its pieces, where they start, and how it ends.
///
/// To add a variant, add a file beside this one that declares it, like
/// `val Variant.Companion.glinski` in `Glinski.kt`, and a string called `variant_` and its
/// id, its name, to HexChessUI's string catalog, and name it in `Variant.all` below. Nothing else
/// names it: no `if (variant == …)` anywhere.
class Variant(
  /// Permanent: appears in saved games.
  val id: ID,
  /// Raised when a rule changes, so a saved game says which rules it was played under.
  val rulesRevision: Int,
  val board: BoardShape,
  val pieces: List<PieceKind>,
  val setup: Setup,
  val promotion: PromotionRule,
  val draws: DrawRules,
  val scoring: Scoring,
) {
  /// ANDROID: the Swift's can be written as a string, `id: "glinski"`. Here `Variant.ID("glinski")`,
  /// or a `String` where `Variant(id = …)` and `Variant.withID(…)` take one.
  @JvmInline
  value class ID(val rawValue: String)

  val rules: Rules = Rules(board = board, pieces = pieces, setup = setup, promotion = promotion, draws = draws)

  fun kind(withID: PieceKind.ID): PieceKind? = pieces.firstOrNull { it.id == withID }

  companion object {
    // ANDROID: the Swift's `all`, every variant in the app, is written by the VariantCatalog
    // plugin from the files of the Variants folder, in the order of their names. Here it is
    // written by hand: a new variant is added to this list too.
    val all: List<Variant> by lazy { listOf(Variant.glinski, Variant.mccooey) }

    fun withID(id: ID): Variant? = all.firstOrNull { it.id == id }

    fun withID(id: String): Variant? = withID(ID(rawValue = id))
  }
}

/// ANDROID: a variant whose id is written as a string, as the Swift's may be.
fun Variant(
  id: String, rulesRevision: Int, board: BoardShape, pieces: List<PieceKind>, setup: Setup,
  promotion: PromotionRule, draws: DrawRules, scoring: Scoring,
): Variant = Variant(Variant.ID(rawValue = id), rulesRevision, board, pieces, setup, promotion, draws, scoring)

/// Where the pieces start, as a list like `"Kg1 Qe1 Pb1"`.
data class Setup(val white: String, val black: Mirror) {
  companion object
}

/// Where pawns promote, and to what. The first choice is the usual one.
data class PromotionRule(val zone: Zone, val choices: List<PieceKind.ID>) {
  /// ANDROID: `tiles`' value, which has no label in the Swift, is `names`.
  sealed interface Zone {
    /// Any tile a pawn cannot push on from.
    data object endOfFile : Zone

    /// These tiles for White, mirrored for Black.
    data class tiles(val names: List<String>) : Zone
  }
}

data class DrawRules(
  /// Moves by each side without a capture or pawn move. Nil for no limit.
  val quietMoveLimit: Int?,
  /// How often a position may occur before the game is drawn. Nil for no limit.
  val repetitionLimit: Int?,
) {
  companion object {
    val standard = DrawRules(quietMoveLimit = 50, repetitionLimit = 3)
  }
}

data class Scoring(
  /// What the side that delivers stalemate scores. Its opponent scores the rest. Half is a draw.
  val stalemate: Double,
)
