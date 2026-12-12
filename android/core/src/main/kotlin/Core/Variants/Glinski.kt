package com.owlorchard.hexchess

private val glinskiPawns = PawnMovement(
  pushes = listOf(HexVector.up),
  captures = listOf(HexVector.upLeft, HexVector.upRight),
  longPushes = mapOf(
    "b1" to 2, "c2" to 2, "d3" to 2, "e4" to 2, "f5" to 2, "g4" to 2, "h3" to 2, "i2" to 2, "k1" to 2,
  ),
  enPassant = true)

private val glinskiVariant = Variant(
  id = Variant.ID("glinski"),
  rulesRevision = 2,
  board = BoardShape.hexagon(side = 6, files = "abcdefghikl"),
  pieces = listOf(
    PieceKind.pawn(glinskiPawns), PieceKind.knight, PieceKind.bishop, PieceKind.rook, PieceKind.queen,
    PieceKind.king),
  setup = Setup(
    "Pb1 Pc2 Pd3 Pe4 Pf5 Pg4 Ph3 Pi2 Pk1 Rc1 Nd1 Qe1 Bf1 Bf2 Bf3 Kg1 Nh1 Ri1",
    black = Mirror.flipped),
  promotion = PromotionRule(
    zone = PromotionRule.Zone.endOfFile,
    choices = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)),
  draws = DrawRules.standard,
  scoring = Scoring(stalemate = 0.75))

/// Władysław Gliński's hexagonal chess, 1936.
val Variant.Companion.glinski: Variant get() = glinskiVariant

val PawnMovement.Companion.glinski: PawnMovement get() = glinskiPawns
