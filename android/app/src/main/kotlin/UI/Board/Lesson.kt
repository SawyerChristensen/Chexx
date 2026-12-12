package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlin.math.abs

/// Pieces alone on a board, each where it stands and with every tile it may go to from there. What
/// a `LessonBoard` shows: one piece, or for the pawn two, one to step up its file and one a step
/// from the end of its file, to be promoted. White's, so that a pawn goes up the screen.
///
/// The Swift's is a value in a view's state; this is an object whose `men` are state, so that the
/// board is drawn again when one moves.
internal class Lesson(kind: PieceKind.ID, val variant: Variant) {
  /// A piece of the lesson, known by the tile it started on.
  ///
  /// `isPromoted`: it reached the end of its file and became another piece. Its lesson learnt, it
  /// goes nowhere more.
  data class Man(val id: Cell, val piece: Piece, val cell: Cell, val isPromoted: Boolean = false)

  /// A piece of `kind` in the middle of the board; for a pawn, two (`starts(of:in:)`).
  var men: List<Man> by mutableStateOf(starts(of = kind, variant = variant).map { Man(id = it, piece = Piece(Side.white, kind), cell = it) })
    private set

  /// The moves `man` may make from where it stands: onto the end of its file, a pawn's step is a
  /// move for each piece it may become.
  fun moves(of: Man): List<Move> {
    if (of.isPromoted) return emptyList()
    // No king to keep out of check: where a piece could go is where it may go.
    return position.reachingMoves(from = of.cell)
  }

  /// Every tile a piece may go to, each once: the tiles lit.
  val targets: List<Cell> get() = tiles(men.flatMap { moves(of = it) })

  /// The tiles `man` may go to, each once: where its dots are while it is picked up.
  fun targets(of: Man): List<Cell> = tiles(moves(of = of))

  /// The tiles `man`, a pawn, would be promoted on, which have a star rather than a dot
  /// (`BoardTargets`).
  fun promotions(of: Man): Set<Cell> = moves(of = of).filter { it.promotion != null }.map { it.to }.toSet()

  /// The moves onto `cell`: one, or a pawn's promotions; none if no piece may go there.
  fun moves(to: Cell): List<Move> {
    for (man in men) {
      val moves = moves(of = man).filter { it.to == to }
      if (moves.isNotEmpty()) return moves
    }
    return emptyList()
  }

  /// Plays `move`, if a piece may make it, and says whether it did.
  fun play(move: Move): Boolean {
    val index = men.indexOfFirst { it.cell == move.from }
    if (index < 0 || !moves(of = men[index]).contains(move)) return false
    val kind = move.promotion
    men = men.toMutableList().also {
      it[index] = if (kind != null) {
        it[index].copy(cell = move.to, piece = Piece(Side.white, kind), isPromoted = true)
      } else {
        it[index].copy(cell = move.to)
      }
    }
    return true
  }

  /// Every piece of the lesson, each in the way of the others.
  private val position: Position
    get() {
      val board = variant.board
      val setup = men.mapNotNull { man ->
        variant.kind(withID = man.piece.kind)?.let { "${it.letter}${board.name(of = man.cell)}" }
      }
      return Position(variant, white = setup.joinToString(" "), black = "")
    }

  private companion object {
    /// Where `moves` go, each tile once.
    fun tiles(moves: List<Move>): List<Cell> = moves.map { it.to }.distinct()

    // MARK: - Where they start

    /// One piece in the middle of the board. Two pawns: one on the tile a pawn starts a game on
    /// nearest the middle, from which it may step one tile or two; and one two files to its left,
    /// a tile under the end of its file, which is not a pawn's first tile, so that it may only step
    /// one, onto the end, and be promoted. Each keeps to its own file and the two never meet.
    fun starts(of: PieceKind.ID, variant: Variant): List<Cell> {
      val kind = of
      val board = variant.board
      val middle = middle(of = board)
      if (kind != PieceKind.ID.pawn) return listOf(middle)
      val start = Position(variant)
      val firstTiles = board.allCells.filter { cell -> start[cell]?.let { it.side == Side.white && it.kind == kind } == true }
      val first = firstTiles.minByOrNull { distance(from = it, to = middle, on = board) } ?: return listOf(middle)
      val file = board.allCells
        .filter { board.file(of = it) == board.file(of = first) - 2 }
        .sortedByDescending { board.rank(of = it) }
      if (file.size <= 1) return listOf(first)
      return listOf(first, file[1])
    }

    /// The tile nearest the middle of the board: on a hexagon, its centre.
    fun middle(of: BoardShape): Cell {
      val board = of
      val tiles = board.coordinates
      val q = tiles.sumOf { it.q }.toDouble() / tiles.size
      val r = tiles.sumOf { it.r }.toDouble() / tiles.size
      fun distance(cell: Cell): Double {
        val tile = board.coordinate(of = cell)
        return steps(tile.q - q, tile.r - r)
      }
      return board.allCells.minByOrNull { distance(it) } ?: Cell(index = 0)
    }

    fun distance(from: Cell, to: Cell, on: BoardShape): Double {
      val a = on.coordinate(of = from)
      val b = on.coordinate(of = to)
      return steps((b.q - a.q).toDouble(), (b.r - a.r).toDouble())
    }

    /// How many steps from one tile to another `dq` and `dr` away.
    fun steps(dq: Double, dr: Double): Double = (abs(dq) + abs(dr) + abs(dq + dr)) / 2
  }
}
