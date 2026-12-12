package com.owlorchard.hexchess

/// A position being played on in place. The CPU thinks on one of these, and `Position` uses one
/// for every question it is asked, so there is a single implementation of the rules.
///
/// One thread owns it.
///
/// ANDROID: a cell and a piece code are `Int`s, and `cells` an `IntArray`. Nothing here makes an
/// object as it plays: an `Undo` is a number, and what else `unmake` restores (the hash, the quiet
/// plies, the en passant right) the board keeps itself, a move on top of the last. So moves are
/// taken back in the order they were made, last first, as the Swift's callers all do.
class Board(position: Position) {
  val rules: Rules = position.rules

  /// A piece code for each cell.
  @JvmField val cells: IntArray = IntArray(rules.cellCount)
  private val royals = IntArray(2)

  /// Zero for White.
  @JvmField var side: Int = 0
  @JvmField var quietPlies: Int = 0
  private var hashBits: Long = 0L
  private var enPassantBits: Int = EnPassant.nonePacked

  /// Describes the pieces, the side to move and any en passant right. Not `quietPlies`.
  var hash: ULong
    get() = hashBits.toULong()
    set(value) {
      hashBits = value.toLong()
    }

  /// Changed with `setEnPassant`, which keeps the hash right.
  internal val enPassant: EnPassant get() = EnPassant(enPassantBits)

  /// What `unmake` restores of each move made and not yet taken back.
  private var savedHashes = LongArray(64)
  private var savedQuietPlies = IntArray(64)
  private var savedEnPassants = IntArray(64)
  private var made = 0

  /// A pawn that just pushed more than one tile, if an enemy pawn attacks a tile it passed over.
  @JvmInline
  internal value class EnPassant(val packed: Int) {
    constructor(pawn: Int, passed: Int, passedFirst: Int) : this(pawn or (passed shl 8) or (passedFirst shl 16))

    val pawn: Int get() = packed and 0xFF
    val passed: Int get() = (packed shr 8) and 0xFF
    val passedFirst: Int get() = (packed shr 16) and 0xFF

    fun passes(cell: Int): Boolean = pawn != noCell && (passed == cell || passedFirst == cell)

    companion object {
      const val nonePacked = 0xFFFFFF
      val none: EnPassant get() = EnPassant(nonePacked)
    }
  }

  /// What `unmake` needs to restore the position exactly.
  ///
  /// ANDROID: the move and the three numbers below in one `Long`; the rest is the board's own.
  @JvmInline
  value class Undo internal constructor(internal val packed: Long) {
    val move: Move get() = Move((packed and 0x1FFFFFF).toInt())

    /// The piece that moved, as it was before any promotion.
    val moved: Int get() = ((packed shr 25) and 0xFF).toInt()

    /// The piece taken, or zero.
    val captured: Int get() = ((packed shr 33) and 0xFF).toInt()
    val capturedOn: Int get() = ((packed shr 41) and 0xFF).toInt()

    internal companion object {
      fun pack(move: Int, moved: Int, captured: Int, capturedOn: Int): Undo = Undo(
        move.toLong() or (moved.toLong() shl 25) or (captured.toLong() shl 33) or (capturedOn.toLong() shl 41))
    }
  }

  enum class Wanted { all, captures }

  companion object {}

  init {
    load(position)
  }

  /// Replaces this with another position of the same variant.
  fun load(position: Position) {
    require(position.rules === rules) { "a board plays one variant" }
    royals.fill(noCell)
    val from = position.cells
    for (cell in from.indices) {
      val code = from[cell]
      cells[cell] = code
      if (rules.isRoyal[code]) royals[code.codeSide] = cell
    }
    side = position.sideToMove.rawValue
    quietPlies = position.quietPlies
    hashBits = position.hash.toLong()
    enPassantBits = position.enPassant.packed
    made = 0
  }

  fun royalCell(of: Int): Int = royals[of]

  // MARK: - Making moves

  /// Plays a move the piece on `move.from` can make, whether or not it leaves its king in check.
  fun make(move: Move): Undo {
    val rules = rules
    val cells = cells
    val from = move.packed and 0xFF
    val to = (move.packed shr 8) and 0xFF
    val moved = cells[from]
    var captured = cells[to]
    var capturedOn = to
    val isPawn = rules.isPawn[moved]
    val right = enPassantBits

    if (isPawn && captured == 0 && EnPassant(right).passes(to) &&
      rules.pawnCaptures.contains(rules.row(moved, from), to)
    ) {
      capturedOn = right and 0xFF
      captured = cells[capturedOn]
    }

    save()

    val keys = rules.keys
    val count = rules.cellCount
    var hash = hashBits
    val landed = if (move.promotes) move.promotionRaw or (moved and 0x10) else moved
    if (captured != 0) {
      cells[capturedOn] = 0
      hash = hash xor keys[captured * count + capturedOn]
    }
    cells[from] = 0
    cells[to] = landed
    hash = hash xor keys[moved * count + from] xor keys[landed * count + to]
    if (rules.isRoyal[moved]) royals[side] = to

    if (right and 0xFF != noCell) {
      hash = hash xor keys[right and 0xFF]
      enPassantBits = EnPassant.nonePacked
    }
    hashBits = hash
    if (isPawn && captured == 0 && rules.allowsEnPassant[moved]) offerEnPassant(moved, from, to)

    quietPlies = if (isPawn || captured != 0) 0 else quietPlies + 1
    side = side xor 1
    hashBits = hashBits xor rules.blackToMoveKey.toLong()
    return Undo.pack(move.packed, moved, captured, capturedOn)
  }

  fun unmake(undo: Undo) {
    val from = (undo.packed and 0xFF).toInt()
    val to = ((undo.packed shr 8) and 0xFF).toInt()
    val moved = undo.moved
    val captured = undo.captured
    side = side xor 1
    cells[to] = 0
    cells[from] = moved
    if (captured != 0) cells[undo.capturedOn] = captured
    if (rules.isRoyal[moved]) royals[side] = from
    restore()
  }

  /// Passes the turn. Only the search does this, to ask how bad doing nothing would be.
  fun makeNull(): Undo {
    save()
    if (enPassantBits and 0xFF != noCell) {
      hashBits = hashBits xor rules.keys[enPassantBits and 0xFF]
      enPassantBits = EnPassant.nonePacked
    }
    quietPlies += 1
    side = side xor 1
    hashBits = hashBits xor rules.blackToMoveKey.toLong()
    return Undo(0L)
  }

  fun unmakeNull(@Suppress("UNUSED_PARAMETER") undo: Undo) {
    side = side xor 1
    restore()
  }

  private fun save() {
    if (made == savedHashes.size) {
      savedHashes = savedHashes.copyOf(made * 2)
      savedQuietPlies = savedQuietPlies.copyOf(made * 2)
      savedEnPassants = savedEnPassants.copyOf(made * 2)
    }
    savedHashes[made] = hashBits
    savedQuietPlies[made] = quietPlies
    savedEnPassants[made] = enPassantBits
    made += 1
  }

  private fun restore() {
    check(made > 0) { "no move to take back" }
    made -= 1
    enPassantBits = savedEnPassants[made]
    quietPlies = savedQuietPlies[made]
    hashBits = savedHashes[made]
  }

  // MARK: - En passant

  /// Notes a long push, but only if it could be captured. Otherwise two identical positions
  /// would count as different and a repeated position would be missed.
  private fun offerEnPassant(pawn: Int, from: Int, to: Int) {
    val paths = rules.pawnPaths
    val firstRow = rules.row(pawn, from) * rules.pathsPerPawn
    for (path in 0 until rules.pathsPerPawn) {
      val steps = paths.firstIndex(firstRow + path, of = to)
      if (steps <= 0) continue
      val start = paths.starts[firstRow + path]
      val first = paths.values[start]
      val last = paths.values[start + steps - 1]
      if (isAttackedByPawns(first, of = side xor 1) || (last != first && isAttackedByPawns(last, of = side xor 1))) {
        setEnPassant(EnPassant(pawn = to, passed = last, passedFirst = first))
      }
      return
    }
  }

  internal fun setEnPassant(right: EnPassant) {
    if (enPassantBits and 0xFF != noCell) hashBits = hashBits xor rules.keys[enPassantBits and 0xFF]
    enPassantBits = right.packed
    if (right.pawn != noCell) hashBits = hashBits xor rules.keys[right.pawn]
  }

  /// ANDROID: the Swift's `isAttacked(_:byPawnsOf:)`, which Kotlin cannot tell from
  /// `isAttacked(_:by:)` by its label alone.
  private fun isAttackedByPawns(cell: Int, of: Int): Boolean {
    val steppers = rules.steppers
    val stepsTo = rules.stepsTo
    for (stepper in steppers.starts[of] until steppers.starts[of + 1]) {
      val code = steppers.values[stepper]
      if (!rules.allowsEnPassant[code]) continue
      val row = rules.row(code, cell)
      for (index in stepsTo.starts[row] until stepsTo.starts[row + 1]) {
        if (cells[stepsTo.values[index]] == code) return true
      }
    }
    return false
  }
}
