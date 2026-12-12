package com.owlorchard.hexchess

/// Checks are answered in full this far into the captures. Further on, positions with many
/// queens would never end.
private const val checkDepth = 2

/// Plays out captures until the position is quiet. Otherwise winning a defended pawn would look
/// good, because the recapture is one move too far away to see.
@Suppress("NAME_SHADOWING")
internal fun Search.searchCaptures(
  ply: Int, alpha: Int, beta: Int, total: Int, inCheck: Boolean, depth: Int = 0,
): Int {
  if (shouldStop()) return 0
  val board = board
  val moves = moves
  val mustEscape = inCheck && depth < checkDepth
  var alpha = alpha
  var best = -Score.infinity
  if (!mustEscape) {
    best = if (board.side == 0) total else -total
    if (best >= beta || ply >= MoveOrdering.maxPly) return best
    alpha = maxOf(alpha, best)
  }
  val standing = best

  val first = moves.count
  board.addMoves(if (mustEscape) Board.Wanted.all else Board.Wanted.captures, to = moves)
  ordering.score(moves, from = first, on = board, remembered = Move.none, ply = ply)

  var tried = 0
  for (index in first until moves.count) {
    val move = moves.takeBest(at = index)
    if (!mustEscape && isPointless(move, standing, alpha)) continue
    val undo = make(move)
    if (board.leftKingInCheck) {
      unmake(undo)
      continue
    }
    tried += 1
    val score = -searchCaptures(
      ply + 1, -beta, -alpha, total + evaluation.change(undo, board), board.isInCheck, depth + 1)
    unmake(undo)
    if (isStopped) {
      moves.cut(to = first)
      return 0
    }
    if (score > best) {
      best = score
      alpha = maxOf(alpha, score)
      if (alpha >= beta) break
    }
  }
  moves.cut(to = first)
  if (mustEscape && tried == 0) return Score.mated(ply)
  return best
}

/// Whether a capture would not be enough even if the piece were free, or gives up a piece for a
/// lesser one that is defended.
private fun Search.isPointless(move: Move, standing: Int, alpha: Int): Boolean {
  if (move.promotes) return false
  val victim = ordering.value(of = board.cells[move.to.raw])
  if (standing + victim * 100 + 200 <= alpha) return true
  return ordering.value(of = board.cells[move.from.raw]) > victim &&
    board.isAttacked(move.to.raw, by = board.side xor 1)
}
