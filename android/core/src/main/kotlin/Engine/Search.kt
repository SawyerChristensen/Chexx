package com.owlorchard.hexchess

import kotlin.math.abs
import kotlin.time.TimeSource

/// Finds the best move in a position. Remembers what it learned for the next one.
///
/// Every score is from the point of view of the side to move, so White's and Black's scores cannot
/// be mixed up. (In 1.x they were, while pondering.) One thread owns it.
class Search(internal val variant: Variant) {
  data class Limits(
    var depth: Int = 60,
    var deadline: TimeSource.Monotonic.ValueTimeMark? = null,
    var nodes: Long = Long.MAX_VALUE,
    /// Try moves of the piece here first: the player has picked it up.
    var firstFrom: Cell? = null,
    // ANDROID: the Swift asks the task it runs in (`Task.isCancelled`), which code that does not
    // suspend cannot do here. Whoever starts a search that may be cancelled says whom to ask.
    var isCancelled: (() -> Boolean)? = null,
  )

  data class Result(var move: Move, var score: Int, var depth: Int, var nodes: Long)

  /// A move and its score: the Swift's `(move: Move, score: Int)`.
  data class Scored(val move: Move, val score: Int)

  internal val evaluation = Evaluation(variant)
  internal val ordering = MoveOrdering(variant)
  internal val table = TranspositionTable()
  internal val moves = MoveStack()
  private val stalemateScore: Int = -Score.forResult(variant.scoring.stalemate)

  val board: Board = Position(variant).board()
  private val path = PathHistory()
  private var limits = Limits()

  /// The variant's draws, read once: an optional number asked for at every position would box.
  private val quietPlyLimit: Int = variant.draws.quietMoveLimit?.let { it * 2 } ?: Int.MAX_VALUE
  private val seesRepetition: Boolean = variant.draws.repetitionLimit != null
  private val isPawn: BooleanArray = variant.rules.isPawn
  private val isRoyal: BooleanArray = variant.rules.isRoyal
  private val cellCount: Int = variant.rules.cellCount

  /// How many positions the last search looked at.
  var nodes = 0L
    private set
  internal var isStopped = false
    private set
  private var rootDepth = 0
  private var nodeLimit = Long.MAX_VALUE

  // MARK: - The root

  /// Searches one move ahead, then two, and so on. Each pass tells the next what to try first,
  /// and leaves a move to play if time runs out.
  fun run(game: Game, limits: Limits, using: SeededGenerator): Result? {
    start(game, limits)
    // Shuffled so that of equally good moves any may be played, and the first found is kept:
    // later scores are only bounds.
    var roots = game.position.legalMoves().shuffled(using = using).toMutableList()
    val first = limits.firstFrom
    // Swift's sort keeps the order of moves it has no reason to exchange.
    if (first != null) roots = (roots.filter { it.from == first } + roots.filter { it.from != first }).toMutableList()
    if (roots.isEmpty()) return null
    var best = Result(move = roots[0], score = 0, depth = 0, nodes = 0)

    val total = evaluation.total(board)
    val startedAt = TimeSource.Monotonic.markNow()
    for (depth in 1..maxOf(1, limits.depth)) {
      val found = searchRoot(roots, depth, total) ?: break
      best = Result(move = found.move, score = found.score, depth = depth, nodes = nodes)
      if (isStopped || abs(best.score) > Score.surelyMate) break
      val deadline = limits.deadline
      if (deadline != null) {
        // The next pass takes several times as long as all so far.
        val now = TimeSource.Monotonic.markNow()
        if (now - startedAt > deadline - now) break
      }
    }
    best.nodes = nodes
    return best
  }

  /// Legal moves and their true scores, for levels that do not always play the best one. Leaves
  /// out moves there was no time for.
  fun scores(game: Game, limits: Limits): List<Scored> {
    start(game, limits)
    rootDepth = limits.depth
    val total = evaluation.total(board)
    val scored = mutableListOf<Scored>()
    for (move in game.position.legalMoves()) {
      val undo = make(move)
      val next = total + evaluation.change(undo, board)
      val score = -search(limits.depth - 1, 1, -Score.infinity, Score.infinity, next, board.isInCheck, true)
      unmake(undo)
      if (isStopped) break
      scored.add(Scored(move, score))
    }
    return scored
  }

  private fun start(game: Game, limits: Limits) {
    this.limits = limits.copy()
    board.load(game.position)
    path.start(with = game.hashes.dropLast(1))
    nodes = 0
    isStopped = false
    rootDepth = 0
    nodeLimit = limits.nodes
    table.startNewSearch()
    ordering.startNewSearch()
  }

  /// Nil if stopped before the first move was finished.
  private fun searchRoot(roots: MutableList<Move>, depth: Int, total: Int): Scored? {
    rootDepth = depth
    var best: Scored? = null
    // The Swift goes through the moves as they stood when the pass began, while it brings each
    // new best to the front.
    for ((index, move) in roots.toList().withIndex()) {
      val alpha = best?.score ?: -Score.infinity
      val undo = make(move)
      val next = total + evaluation.change(undo, board)
      val inCheck = board.isInCheck
      var score = alpha + 1
      if (best != null) {
        score = -search(depth - 1, 1, -alpha - 1, -alpha, next, inCheck, true)
      }
      if (best == null || score > alpha) {
        score = -search(depth - 1, 1, -Score.infinity, -alpha, next, inCheck, true)
      }
      unmake(undo)
      if (isStopped) break
      if (best == null || score > alpha) {
        best = Scored(move, score)
        roots.removeAt(index)
        roots.add(0, move)
      }
    }
    return best
  }

  // MARK: - The tree

  /// The score of the position, if it lies between `alpha` and `beta`; otherwise only a bound.
  @Suppress("NAME_SHADOWING")
  private fun search(
    depth: Int, ply: Int, alpha: Int, beta: Int, total: Int, inCheck: Boolean, mayPass: Boolean,
  ): Int {
    if (shouldStop()) return 0
    if (isDraw) return Score.draw

    // Look further when in check: the threat is not over yet. Only so far, because a game may
    // have a check to give on every move.
    val depth = if (inCheck && ply < rootDepth * 2) depth + 1 else depth
    if (depth <= 0 || ply >= MoveOrdering.maxPly) {
      return searchCaptures(ply, alpha, beta, total, inCheck, 0)
    }

    // No move here can beat a mate already found nearer the root.
    var alpha = maxOf(alpha, Score.mated(ply))
    val beta = minOf(beta, -Score.mated(ply + 1))
    if (alpha >= beta) return alpha

    val hash = board.hash
    val isWide = beta - alpha > 1
    var remembered = Move.none
    val entry = table[hash]
    if (entry.exists) {
      remembered = entry.move
      if (!isWide && entry.depth >= depth) {
        val score = Score.toNode(entry.score, ply)
        when (entry.bound) {
          TranspositionTable.Bound.exact -> return score
          TranspositionTable.Bound.atLeast -> if (score >= beta) return score
          TranspositionTable.Bound.atMost -> if (score <= alpha) return score
          TranspositionTable.Bound.none -> {}
        }
      }
    }

    if (mayPass && !isWide && !inCheck && depth >= 3 && hasPieceBesidesPawns) {
      val score = searchPassing(depth, ply, beta, total)
      if (score != noScore) return score
    }

    val startAlpha = alpha
    var best = -Score.infinity
    var bestMove = Move.none
    var tried = 0

    val first = moves.count
    board.addMoves(to = moves)
    ordering.score(moves, from = first, on = board, remembered = remembered, ply = ply)

    for (index in first until moves.count) {
      val move = moves.takeBest(at = index)
      val undo = make(move)
      if (board.leftKingInCheck) {
        unmake(undo)
        continue
      }
      tried += 1
      val isQuiet = undo.captured == 0 && !move.promotes
      val givesCheck = board.isInCheck
      val next = total + evaluation.change(undo, board)

      var score: Int
      if (tried == 1) {
        score = -search(depth - 1, ply + 1, -beta, -alpha, next, givesCheck, true)
      } else {
        // A quick look first; the full one only if the move might be the new best.
        val reduced =
          if (isQuiet && !inCheck && !givesCheck && depth >= 3 && tried > 3) (if (tried > 12 && depth >= 5) 2 else 1)
          else 0
        score = -search(depth - 1 - reduced, ply + 1, -alpha - 1, -alpha, next, givesCheck, true)
        if (score > alpha && reduced > 0) {
          score = -search(depth - 1, ply + 1, -alpha - 1, -alpha, next, givesCheck, true)
        }
        if (score > alpha && score < beta) {
          score = -search(depth - 1, ply + 1, -beta, -alpha, next, givesCheck, true)
        }
      }
      unmake(undo)
      if (isStopped) {
        moves.cut(to = first)
        return 0
      }

      if (score > best) {
        best = score
        bestMove = move
        alpha = maxOf(alpha, score)
        if (alpha >= beta) {
          if (isQuiet) ordering.remember(bestMove, by = undo.moved, depth = depth, ply = ply)
          break
        }
      }
    }
    moves.cut(to = first)

    if (tried == 0) return if (inCheck) Score.mated(ply) else stalemateScore
    table.store(
      hash, bestMove, score = best, depth = depth, ply = ply,
      bound = if (best >= beta) TranspositionTable.Bound.atLeast
      else if (best > startAlpha) TranspositionTable.Bound.exact
      else TranspositionTable.Bound.atMost)
    return best
  }

  /// If letting the other side move twice still leaves this position too good for them to allow,
  /// there is no need to look for a real move. `noScore` where the Swift gives nil.
  private fun searchPassing(depth: Int, ply: Int, beta: Int, total: Int): Int {
    path.append(board.hash)
    val undo = board.makeNull()
    val score = -search(depth - 3, ply + 1, -beta, -beta + 1, total, false, false)
    path.removeLast()
    board.unmakeNull(undo)
    if (isStopped || score < beta) return noScore
    return if (score > Score.surelyMate) beta else score
  }

  // MARK: - Moves and draws

  internal fun make(move: Move): Board.Undo {
    path.append(board.hash)
    return board.make(move)
  }

  internal fun unmake(undo: Board.Undo) {
    board.unmake(undo)
    path.removeLast()
  }

  /// One repetition is enough: if it was best to come back here once, it will be again.
  private val isDraw: Boolean
    get() {
      if (board.quietPlies >= quietPlyLimit) return true
      return seesRepetition && path.contains(board.hash, within = board.quietPlies)
    }

  /// Passing is never right in an ending where having to move is what loses.
  private val hasPieceBesidesPawns: Boolean
    get() {
      val cells = board.cells
      val side = board.side
      for (cell in 0 until cellCount) {
        val code = cells[cell]
        if (code != 0 && code shr 4 == side && !isPawn[code] && !isRoyal[code]) return true
      }
      return false
    }

  internal fun shouldStop(): Boolean {
    nodes += 1
    if (isStopped) return true
    if (nodes >= nodeLimit) {
      isStopped = true
    } else if (nodes and 1023L == 0L) {
      isStopped = limits.isCancelled?.invoke() == true || limits.deadline?.hasPassedNow() == true
    }
    return isStopped
  }

  private companion object {
    /// No score: beyond any a search gives.
    const val noScore = Int.MIN_VALUE
  }
}
