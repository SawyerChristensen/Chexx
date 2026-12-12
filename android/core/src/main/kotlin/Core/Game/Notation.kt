package com.owlorchard.hexchess

/// ANDROID: the Swift's `MoveRecord(_:checkers:isMate:variant:)`.
internal fun MoveRecord(undo: Board.Undo, checkers: List<Cell>, isMate: Boolean, variant: Variant): MoveRecord {
  val move = undo.move
  val piece = Piece(code = undo.moved)!!
  return MoveRecord(
    move = move,
    piece = piece,
    captured = Piece(code = undo.captured),
    capturedOn = if (undo.captured == 0) null else Cell(index = undo.capturedOn),
    checkers = checkers,
    isCheckmate = isMate,
    notation = notation(
      move, piece, captures = undo.captured != 0, check = checkers.isNotEmpty(), mate = isMate, variant))
}

/// Two pieces able to reach the same tile are not told apart, as in 1.x.
private fun notation(
  move: Move, piece: Piece, captures: Boolean, check: Boolean, mate: Boolean, variant: Variant,
): String {
  val board = variant.board
  val text = StringBuilder()
  if (!variant.rules.isPawn[piece.code]) {
    text.append(variant.letter(of = piece.kind))
  } else if (captures) {
    text.append(board.files[board.file(of = move.from)])
  }
  if (captures) text.append("x")
  text.append(board.name(of = move.to))
  move.promotion?.let { text.append("=").append(variant.letter(of = it)) }
  if (mate) text.append("#") else if (check) text.append("+")
  return text.toString()
}

internal fun Variant.letter(of: PieceKind.ID): Char = kind(withID = of)?.letter ?: '?'
