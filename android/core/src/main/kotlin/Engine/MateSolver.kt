package com.owlorchard.hexchess

/// Whether the side to move can force checkmate within a few moves, worked out by trying every
/// move: a proof, where the CPU's search, which prunes, gives only its opinion. For the puzzle
/// miner, which must know that a puzzle has one answer and no more; the app does not use it.
///
/// Stalemate is not mate, though Gliński's game scores it as most of a win. Draws by repetition
/// and by the quiet-move limit are not looked for: a puzzle starts with no moves behind it and is
/// over in five.
///
/// One thread owns it.
class MateSolver(variant: Variant) {
  /// A move that mates and the fewest moves it takes: the Swift's `(move: Move, moves: Int)`.
  data class Mating(val move: Move, val moves: Int)

  private val board: Board = Position(variant).board()
  private val moves = MoveStack()

  /// The reply that last got the defender out, by how many moves the attacker had left. Tried
  /// first: what stops one attempt at a mate usually stops the next.
  private val lastEscape = IntArray(longest + 1) { Move.none.packed }

  /// Positions looked at since this was made.
  var nodes = 0L
    private set

  companion object {
    /// The longest mate that can be asked about.
    const val longest = 6

    private const val illegal = 0
    private const val losesAnyway = 1
    private const val getsOut = 2
  }

  /// Every legal move that forces mate within `limit` moves, itself included, with the fewest
  /// it takes against the best defence.
  fun matingMoves(`in`: Position, within: Int): List<Mating> {
    val position = `in`
    val limit = within
    require(limit in 1..longest)
    board.load(position)
    val found = mutableListOf<Mating>()
    for (move in position.legalMoves()) {
      val undo = board.make(move)
      val left = (0 until limit).firstOrNull { isLost(within = it) }
      if (left != null) found.add(Mating(move, left + 1))
      board.unmake(undo)
    }
    return found
  }

  /// Whether the side to move can force mate within `limit` moves. Stops at the first way found.
  /// - Parameter startingWithCheck: look only at first moves that give check. Many times
  ///   quicker, and misses only the mates that start quietly.
  fun canMate(`in`: Position, within: Int, startingWithCheck: Boolean = false): Boolean {
    val position = `in`
    val limit = within
    require(limit in 1..longest)
    board.load(position)
    if (!startingWithCheck) return canMate(within = limit)
    for (move in position.legalMoves()) {
      val undo = board.make(move)
      val mates = board.isInCheck && isLost(within = limit - 1)
      board.unmake(undo)
      if (mates) return true
    }
    return false
  }

  // MARK: - The tree

  /// The side to move, the attacker, has a move after which the defender is lost.
  private fun canMate(within: Int): Boolean {
    val first = moves.count
    board.addMoves(to = moves)
    for (index in first until moves.count) {
      val undo = board.make(moves[index])
      val mates = !board.leftKingInCheck && isLost(within = within - 1)
      board.unmake(undo)
      if (mates) {
        moves.cut(to = first)
        return true
      }
    }
    moves.cut(to = first)
    return false
  }

  /// The side to move, the defender, is mated now, or whatever it plays the attacker can mate
  /// within `left` more moves.
  private fun isLost(within: Int): Boolean {
    val left = within
    nodes += 1
    val first = moves.count
    val lost = isLost(left, first)
    moves.cut(to = first)
    return lost
  }

  private fun isLost(left: Int, first: Int): Boolean {
    if (left == 0) {
      if (!board.isInCheck) return false
      board.addMoves(to = moves)
      for (index in first until moves.count) if (isLegal(moves[index])) return false
      return true
    }

    board.addMoves(to = moves)
    var canMove = false
    val escape = Move(lastEscape[left])
    if (escape != Move.none && holds(escape, from = first)) {
      val tried = reply(escape, left)
      if (tried == getsOut) return false
      if (tried != illegal) canMove = true
    }
    for (index in first until moves.count) {
      val move = moves[index]
      if (move == escape) continue
      val tried = reply(move, left)
      if (tried == getsOut) {
        lastEscape[left] = move.packed
        return false
      }
      if (tried != illegal) canMove = true
    }
    // Without a move, it is mate if the king is in check and stalemate if not.
    return canMove || board.isInCheck
  }

  /// Whether a reply is legal and leaves the attacker without a mate within `left` moves:
  /// `getsOut`, or else `illegal` or `losesAnyway`, which the Swift tells apart by setting a
  /// `canMove` passed `inout`.
  private fun reply(move: Move, left: Int): Int {
    val undo = board.make(move)
    val result = if (board.leftKingInCheck) illegal else if (canMate(within = left)) losesAnyway else getsOut
    board.unmake(undo)
    return result
  }

  /// Whether a move is among those from `first` on.
  private fun holds(move: Move, from: Int): Boolean {
    for (index in from until moves.count) if (moves[index] == move) return true
    return false
  }

  private fun isLegal(move: Move): Boolean {
    val undo = board.make(move)
    val legal = !board.leftKingInCheck
    board.unmake(undo)
    return legal
  }
}
