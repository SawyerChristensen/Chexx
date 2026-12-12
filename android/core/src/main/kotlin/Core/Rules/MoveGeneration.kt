package com.owlorchard.hexchess

// ANDROID: `Board.Wanted` (all, captures) is declared in `Board`: Kotlin cannot add a type to a
// class from another file.

/// Adds every move of the side to move, including those that leave its king in check.
/// "Captures" includes promotions.
fun Board.addMoves(wanted: Board.Wanted = Board.Wanted.all, to: MoveStack) {
  val cells = cells
  val side = side
  for (cell in 0 until rules.cellCount) {
    val code = cells[cell]
    if (code != 0 && code shr 4 == side) addMoves(wanted, from = cell, code, to = to)
  }
}

/// Adds the moves of the piece on one tile, whoever it belongs to.
internal fun Board.addMoves(wanted: Board.Wanted, from: Int, code: Int, to: MoveStack) {
  val rules = rules
  if (rules.isPawn[code]) {
    addPawnMoves(wanted, from, code, to)
    return
  }

  val cells = cells
  val all = wanted == Board.Wanted.all
  val mine = code shr 4

  var slides = rules.slides[code]
  if (slides != 0) {
    val starts = rules.rays.starts
    val tiles = rules.rays.values
    val firstRay = from * rules.directionCount
    while (slides != 0) {
      val ray = firstRay + slides.countTrailingZeroBits()
      var index = starts[ray]
      val end = starts[ray + 1]
      while (index < end) {
        val tile = tiles[index]
        val target = cells[tile]
        if (target == 0) {
          if (all) to.append(from, tile)
        } else {
          if (target shr 4 != mine) to.append(from, tile)
          break
        }
        index += 1
      }
      slides = slides and (slides - 1)
    }
  }

  val leaps = rules.leaps
  val row = rules.row(code, from)
  var index = leaps.starts[row]
  val end = leaps.starts[row + 1]
  while (index < end) {
    val tile = leaps.values[index]
    val target = cells[tile]
    if (if (target == 0) all else target shr 4 != mine) to.append(from, tile)
    index += 1
  }
}

private fun Board.addPawnMoves(wanted: Board.Wanted, from: Int, code: Int, moves: MoveStack) {
  val rules = rules
  val cells = cells
  val all = wanted == Board.Wanted.all
  val row = rules.row(code, from)
  val promotes = rules.promotes
  val firstPromotes = code * rules.cellCount

  val paths = rules.pawnPaths
  for (path in 0 until rules.pathsPerPawn) {
    var index = paths.starts[row * rules.pathsPerPawn + path]
    val end = paths.starts[row * rules.pathsPerPawn + path + 1]
    while (index < end) {
      val tile = paths.values[index]
      if (cells[tile] != 0) break
      val promotion = promotes[firstPromotes + tile]
      if (all || promotion) addPawnMove(from, tile, promotion, moves)
      index += 1
    }
  }

  val captures = rules.pawnCaptures
  var index = captures.starts[row]
  val end = captures.starts[row + 1]
  while (index < end) {
    val tile = captures.values[index]
    val target = cells[tile]
    val canCapture =
      if (target != 0) target shr 4 != code shr 4 else enPassant.passes(tile) && code shr 4 == side
    if (canCapture) addPawnMove(from, tile, promotes[firstPromotes + tile], moves)
    index += 1
  }
}

private fun Board.addPawnMove(from: Int, to: Int, promotes: Boolean, moves: MoveStack) {
  if (!promotes) {
    moves.append(from, to)
    return
  }
  for (kind in rules.promotionChoices) moves.append(from, to, promotion = kind)
}

// MARK: - Legal moves

internal fun Board.isLegal(move: Move): Boolean {
  val undo = make(move)
  val legal = !leftKingInCheck
  unmake(undo)
  return legal
}

/// Legal moves of the side to move, optionally of one piece.
internal fun Board.legalMoves(from: Int? = null): List<Move> {
  val moves = MoveStack()
  if (from != null) {
    val code = cells[from]
    if (code != 0 && code.codeSide == side) addMoves(Board.Wanted.all, from = from, code, to = moves)
  } else {
    addMoves(to = moves)
  }
  val legal = ArrayList<Move>()
  for (index in 0 until moves.count) if (isLegal(moves[index])) legal.add(moves[index])
  return legal
}

val Board.hasLegalMove: Boolean
  get() {
    val moves = MoveStack()
    addMoves(to = moves)
    for (index in 0 until moves.count) if (isLegal(moves[index])) return true
    return false
  }
