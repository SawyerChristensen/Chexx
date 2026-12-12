package com.owlorchard.hexchess

/// ANDROID: a piece and its tile, a tuple `(cell:, piece:)` in the Swift.
data class PlacedPiece(val cell: Cell, val piece: Piece)

/// The pieces, whose turn it is, and any en passant right. An immutable value: to make a move,
/// ask for the position after it.
class Position private constructor(
  val rules: Rules,
  internal val cells: IntArray,
  internal val enPassant: Board.EnPassant,
  val sideToMove: Side,
  /// Moves by either side since a capture or pawn move.
  val quietPlies: Int,
  /// Equal for positions with the same pieces, side to move and en passant right.
  val hash: ULong,
) {
  /// A variant's starting position.
  constructor(variant: Variant) : this(rules = variant.rules, pieces = variant.rules.setup, sideToMove = Side.white)

  /// Any position, written like a `Setup`. For tests, puzzles and the tutorial.
  constructor(variant: Variant, white: String, black: String, sideToMove: Side = Side.white) : this(
    rules = variant.rules,
    pieces = listOf(Side.white to white, Side.black to black).flatMap { (side, text) ->
      Setup.parse(text, variant.rules.kinds, variant.rules.board).map { PlacedPiece(it.cell, Piece(side, it.kind)) }
    },
    sideToMove = sideToMove)

  private constructor(rules: Rules, pieces: List<PlacedPiece>, sideToMove: Side) : this(
    rules = rules, cells = cells(rules, pieces), sideToMove = sideToMove)

  private constructor(rules: Rules, cells: IntArray, sideToMove: Side) : this(
    rules = rules, cells = cells, enPassant = Board.EnPassant.none, sideToMove = sideToMove, quietPlies = 0,
    hash = hash(rules, cells, sideToMove))

  constructor(board: Board) : this(
    rules = board.rules, cells = board.cells.copyOf(), enPassant = board.enPassant,
    sideToMove = if (board.side == 0) Side.white else Side.black, quietPlies = board.quietPlies, hash = board.hash)

  /// A board to play on from here.
  fun board(): Board = Board(this)

  // MARK: - Pieces

  operator fun get(cell: Cell): Piece? = Piece(code = cells[cell.index])

  /// Every piece and its tile, in tile order.
  val pieces: List<PlacedPiece>
    get() = cells.indices.mapNotNull { index ->
      Piece(code = cells[index])?.let { PlacedPiece(Cell(index = index), it) }
    }

  fun pieces(of: Side): List<PlacedPiece> = pieces.filter { it.piece.side == of }

  /// The king's tile, or that of whatever a variant uses for one. Nil only in a position set up
  /// without one.
  fun royalCell(of: Side): Cell? = pieces.firstOrNull { it.piece.side == of && rules.isRoyal[it.piece.code] }?.cell

  // MARK: - Moves

  fun legalMoves(): List<Move> = board().legalMoves()

  /// Empty unless the tile holds a piece of the side to move.
  fun legalMoves(from: Cell): List<Move> = board().legalMoves(from = from.raw)

  val hasLegalMove: Boolean get() = board().hasLegalMove

  /// Where the piece on a tile could go if checks and turns did not matter.
  fun reach(from: Cell): List<Cell> = reachingMoves(from = from).map { it.to }

  /// The moves the piece on a tile could make if checks and turns did not matter: `reach(from:)`
  /// with what a pawn may become, a move for each piece.
  fun reachingMoves(from: Cell): List<Move> {
    val moves = MoveStack()
    board().addMoves(Board.Wanted.all, from = from.raw, cells[from.index], to = moves)
    return (0 until moves.count).map { moves[it] }
  }

  /// The position after a move the piece can make.
  fun applying(move: Move): Position {
    val board = board()
    board.make(move)
    return Position(board)
  }

  // MARK: - Check

  val isInCheck: Boolean get() = board().isInCheck

  /// The pieces giving check.
  val checkers: List<Cell>
    get() {
      val board = board()
      val side = sideToMove.rawValue
      return board.attackers(of = board.royalCell(of = side), by = side xor 1).map { Cell(index = it) }
    }

  override fun equals(other: Any?): Boolean =
    other is Position && cells.contentEquals(other.cells) && sideToMove == other.sideToMove &&
      enPassant == other.enPassant && quietPlies == other.quietPlies

  override fun hashCode(): Int = hash.hashCode() * 31 + quietPlies

  // MARK: - For tests

  /// The hash worked out from the pieces rather than carried from move to move.
  val hashFromScratch: ULong
    get() {
      var hash = hash(rules, cells, sideToMove)
      if (enPassant.pawn != noCell) hash = hash xor rules.enPassantKey(enPassant.pawn)
      return hash
    }

  fun attackers(of: Cell, by: Side): List<Cell> =
    board().attackers(of = of.raw, by = by.rawValue).map { Cell(index = it) }

  companion object {
    private fun cells(rules: Rules, pieces: List<PlacedPiece>): IntArray {
      val cells = IntArray(rules.cellCount)
      for ((cell, piece) in pieces) cells[cell.index] = piece.code
      return cells
    }

    private fun hash(rules: Rules, cells: IntArray, sideToMove: Side): ULong {
      var hash = if (sideToMove == Side.black) rules.blackToMoveKey else 0uL
      for (cell in cells.indices) if (cells[cell] != 0) hash = hash xor rules.key(cells[cell], cell)
      return hash
    }
  }
}
