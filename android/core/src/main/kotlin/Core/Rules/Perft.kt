package com.owlorchard.hexchess

/// How many ways the next `depth` moves can be played. Any change to it is a change to the
/// rules, so this is the first thing to check after touching them.
fun Position.perft(depth: Int): Long = if (depth == 0) 1L else board().perft(depth, MoveStack())

private fun Board.perft(depth: Int, moves: MoveStack): Long {
  val first = moves.count
  addMoves(to = moves)
  var nodes = 0L
  for (index in first until moves.count) {
    val undo = make(moves[index])
    if (!leftKingInCheck) nodes += if (depth == 1) 1L else perft(depth - 1, moves)
    unmake(undo)
  }
  moves.cut(to = first)
  return nodes
}
