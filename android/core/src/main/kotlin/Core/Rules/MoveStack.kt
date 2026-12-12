package com.owlorchard.hexchess

/// Moves waiting to be tried, each with a score to sort by. A search pushes the moves of each
/// position on top of the last one's and cuts them off again when it is done, so it never allocates.
///
/// ANDROID: a move is kept as its number (`Move` is a value class), so neither adding one nor
/// reading one makes an object.
class MoveStack {
  private var moves = IntArray(1024)
  private var scores = IntArray(1024)

  var count: Int = 0
    private set

  operator fun get(index: Int): Move = Move(moves[index])

  fun setScore(score: Int, at: Int) {
    scores[at] = score
  }

  fun append(move: Move) {
    if (count == moves.size) grow()
    moves[count] = move.packed
    count += 1
  }

  internal fun append(from: Int, to: Int) {
    if (count == moves.size) grow()
    moves[count] = from or (to shl 8)
    count += 1
  }

  /// A move with a promotion, the kind as its number.
  internal fun append(from: Int, to: Int, promotion: Int) {
    if (count == moves.size) grow()
    moves[count] = from or (to shl 8) or (promotion shl 16) or Move.hasPromotion
    count += 1
  }

  fun cut(to: Int) {
    count = to
  }

  /// Brings the highest-scored move from `index` onwards to `index` and gives it back. Usually
  /// only a few moves of a position are tried, so this beats sorting them all.
  fun takeBest(at: Int): Move {
    val count = count
    val moves = moves
    val scores = scores
    var best = at
    var other = at + 1
    while (other < count) {
      if (scores[other] > scores[best]) best = other
      other += 1
    }
    if (best != at) {
      val move = moves[best]
      moves[best] = moves[at]
      moves[at] = move
      val score = scores[best]
      scores[best] = scores[at]
      scores[at] = score
    }
    return Move(moves[at])
  }

  private fun grow() {
    moves = moves.copyOf(moves.size * 2)
    scores = scores.copyOf(scores.size * 2)
  }
}
