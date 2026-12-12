package com.owlorchard.hexchess

private val mccooeyPawns = PawnMovement(
  pushes = listOf(HexVector.up),
  captures = listOf(HexVector.up + HexVector.upLeft, HexVector.up + HexVector.upRight),
  longPushes = mapOf("c1" to 2, "d2" to 2, "e3" to 2, "g3" to 2, "h2" to 2, "i1" to 2),
  enPassant = true)

private val mccooeyVariant = Variant(
  id = Variant.ID("mccooey"),
  rulesRevision = 1,
  board = BoardShape.hexagon(side = 6, files = "abcdefghikl"),
  pieces = listOf(
    PieceKind.pawn(mccooeyPawns), PieceKind.knight, PieceKind.bishop, PieceKind.rook, PieceKind.queen,
    PieceKind.king),
  setup = Setup(
    "Pc1 Pd2 Pe3 Pf4 Pg3 Ph2 Pi1 Rd1 Qe1 Bf1 Bf2 Bf3 Ne2 Kg1 Ng2 Rh1",
    black = Mirror.flipped),
  promotion = PromotionRule(
    zone = PromotionRule.Zone.endOfFile,
    choices = listOf(PieceKind.ID.queen, PieceKind.ID.rook, PieceKind.ID.bishop, PieceKind.ID.knight)),
  draws = DrawRules.standard,
  scoring = Scoring(stalemate = 0.5))

/// Dave McCooey and Richard Honeycutt's hexagonal chess, 1978–79: Gliński's board and pieces,
/// seven pawns a side that capture like bishops, and stalemate a draw.
///
/// The setup is the one Wikipedia's diagram of the game is drawn from
/// (commons.wikimedia.org, File:McCooey_chess_setup.svg). Its en passant example, a pawn on d5
/// taking one that went from e8 to e6, is in `McCooeyTests` (`Tests/Core`).
val Variant.Companion.mccooey: Variant get() = mccooeyVariant

/// One step up its file, and captures one step along either forward diagonal, as a bishop
/// would. Every pawn but the centre one may push two from where it starts.
val PawnMovement.Companion.mccooey: PawnMovement get() = mccooeyPawns
