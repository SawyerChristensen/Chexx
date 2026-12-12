package com.owlorchard.hexchess

import kotlin.math.abs

/// Pawns that capture like bishops, and never en passant.
private val bishopPawnsVariant = Variant(
  id = "test-bishop-pawns",
  rulesRevision = 1,
  board = BoardShape.hexagon(side = 6, files = "abcdefghikl"),
  pieces = listOf(
    PieceKind.pawn(PawnMovement(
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

/// A 127-tile board, an invented piece, triple pushes, three-way pawns, and a rotated setup.
private val largeVariant = Variant(
  id = "test-large",
  rulesRevision = 1,
  board = BoardShape.hexagon(side = 7, files = "abcdefghijklm"),
  pieces = listOf(
    PieceKind.pawn(PawnMovement(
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

/// A board that is not a hexagon.
private val irregularVariant = Variant(
  id = "test-irregular",
  rulesRevision = 1,
  board = BoardShape(
    coordinates = BoardShape.hexagon(side = 5, files = "abcdefghi").coordinates.filter {
      abs(it.q) < 4 || it.r + it.q / 2 == 0
    },
    files = "abcdefghi"),
  pieces = listOf(
    PieceKind.pawn(PawnMovement(
      pushes = listOf(HexVector.up), captures = listOf(HexVector.upLeft, HexVector.upRight),
      longPushes = mapOf("d2" to 2, "e3" to 3, "f2" to 2), enPassant = true)),
    PieceKind.knight, PieceKind.rook, PieceKind.queen, PieceKind.king),
  setup = Setup("Ke1 Qe2 Rd1 Nf1 Pd2 Pe3 Pf2", black = Mirror.flipped),
  promotion = PromotionRule(zone = PromotionRule.Zone.endOfFile, choices = listOf(PieceKind.ID.queen)),
  draws = DrawRules.standard,
  scoring = Scoring(stalemate = 0.5))

private val everyTestVariant: List<Variant> = Variant.all + listOf(bishopPawnsVariant, largeVariant, irregularVariant)

/// Every variant in the app, then games that differ from Gliński's in every way a variant may,
/// which are not for playing. A variant added to the app is tested with these by itself.
val Variant.Companion.testVariants: List<Variant> get() = everyTestVariant

val Variant.Companion.bishopPawns: Variant get() = bishopPawnsVariant
val Variant.Companion.large: Variant get() = largeVariant
val Variant.Companion.irregular: Variant get() = irregularVariant
