package com.owlorchard.hexchess

/// How every piece of a variant moves from every tile, worked out once for `Rules`.
internal class CompiledPieces(val board: BoardShape, pieces: List<PieceKind>, val mirror: Mirror) {
  val directions: List<HexVector>

  val rays = ArrayList<IntArray>()
  val slides = IntArray(Piece.codeCount)
  val slidesSeenFrom = IntArray(Piece.codeCount)
  val leaps: Array<IntArray>
  val pawnCaptures: Array<IntArray>
  val pawnPaths: Array<IntArray>
  val isPawn = BooleanArray(Piece.codeCount)
  val allowsEnPassant = BooleanArray(Piece.codeCount)
  val steppers = listOf(ArrayList<Int>(), ArrayList<Int>())
  val stepsTo: Array<IntArray>
  val pathsPerPawn: Int

  init {
    require(
      pieces.all { it.id.rawValue in 1..15 } && pieces.map { it.id }.toSet().size == pieces.size
    ) { "piece kinds need different numbers from 1 to 15" }

    directions = directions(of = pieces, mirror = mirror)
    require(directions.size <= 32) { "at most 32 slide directions" }

    pathsPerPawn = pieces.maxOfOrNull { kind ->
      val movement = kind.movement
      if (movement is Movement.pawn) movement.movement.pushes.size else 0
    } ?: 0

    val rows = Piece.codeCount * board.cellCount
    leaps = Array(rows) { IntArray(0) }
    pawnCaptures = Array(rows) { IntArray(0) }
    stepsTo = Array(rows) { IntArray(0) }
    pawnPaths = Array(rows * pathsPerPawn) { IntArray(0) }

    for (cell in board.allCells) {
      for (direction in directions) rays.add(ray(from = cell, direction, limit = Int.MAX_VALUE))
    }
    for (kind in pieces) {
      for (side in Side.entries) compile(kind, side)
    }
  }

  private fun compile(kind: PieceKind, side: Side) {
    val code = Piece(side, kind.id).code
    when (val movement = kind.movement) {
      is Movement.steps -> {
        for (step in movement.slides.map { facing(it, side) }) {
          slides[code] = slides[code] or (1 shl directions.indexOf(step))
          slidesSeenFrom[code] = slidesSeenFrom[code] or (1 shl directions.indexOf(-step))
        }
        if (movement.leaps.isNotEmpty()) steppers[side.rawValue].add(code)
        for (cell in board.allCells) {
          leaps[row(code, cell)] = targets(of = movement.leaps, from = cell, side)
          stepsTo[row(code, cell)] = targets(of = movement.leaps.map { -it }, from = cell, side)
        }
      }

      is Movement.pawn -> {
        val pawn = movement.movement
        isPawn[code] = true
        allowsEnPassant[code] = pawn.enPassant
        steppers[side.rawValue].add(code)
        val longPushes = longPushes(of = pawn, side)
        for (cell in board.allCells) {
          pawnCaptures[row(code, cell)] = targets(of = pawn.captures, from = cell, side)
          stepsTo[row(code, cell)] = targets(of = pawn.captures.map { -it }, from = cell, side)
          for ((path, push) in pawn.pushes.withIndex()) {
            pawnPaths[row(code, cell) * pathsPerPawn + path] =
              ray(from = cell, facing(push, side), limit = longPushes[cell.index] ?: 1)
          }
        }
      }
    }
  }

  /// By row: whether a pawn arriving on the tile promotes.
  fun promotionTiles(zone: PromotionRule.Zone): BooleanArray {
    val result = BooleanArray(Piece.codeCount * board.cellCount)
    for (code in isPawn.indices) {
      if (!isPawn[code]) continue
      val side = if (code.codeSide == 0) Side.white else Side.black
      for (cell in board.allCells) {
        result[row(code, cell)] = when (zone) {
          PromotionRule.Zone.endOfFile ->
            (0 until pathsPerPawn).all { pawnPaths[row(code, cell) * pathsPerPawn + it].isEmpty() }
          is PromotionRule.Zone.tiles -> zone.names.any { tile(it, side) == cell }
        }
      }
    }
    return result
  }

  // MARK: - Geometry

  private fun row(code: Int, cell: Cell): Int = code * board.cellCount + cell.index

  /// A direction written from White's side, as `side` sees it.
  private fun facing(step: HexVector, side: Side): HexVector =
    if (side == Side.white) step else mirror.apply(to = step)

  private fun tile(name: String, side: Side): Cell? {
    val cell = board.cell(named = name) ?: error("no tile $name")
    return if (side == Side.white) cell else board.cell(at = mirror.apply(to = board.coordinate(of = cell)))
  }

  /// By the cell's index.
  private fun longPushes(of: PawnMovement, side: Side): Map<Int, Int> {
    val result = HashMap<Int, Int>()
    for ((name, steps) in of.longPushes) {
      require(steps <= 3) { "a pawn pushes at most three tiles" }
      tile(name, side)?.let { result[it.index] = steps }
    }
    return result
  }

  private fun targets(of: List<HexVector>, from: Cell, side: Side): IntArray =
    of.mapNotNull { board.cell(at = board.coordinate(of = from) + facing(it, side))?.raw }.toIntArray()

  private fun ray(from: Cell, direction: HexVector, limit: Int): IntArray {
    val result = ArrayList<Int>()
    var tile = board.coordinate(of = from) + direction
    while (result.size < limit) {
      val next = board.cell(at = tile) ?: break
      result.add(next.raw)
      tile = tile + direction
    }
    return result.toIntArray()
  }

  /// Every direction any piece slides in, and its opposite.
  private fun directions(of: List<PieceKind>, mirror: Mirror): List<HexVector> {
    val result = ArrayList<HexVector>()
    for (kind in of) {
      val movement = kind.movement as? Movement.steps ?: continue
      for (step in movement.slides.flatMap { listOf(it, -it, mirror.apply(to = it), -mirror.apply(to = it)) }) {
        if (!result.contains(step)) result.add(step)
      }
    }
    return result
  }
}

/// ANDROID: a tile and the kind of piece on it, a tuple in the Swift.
internal data class PlacedKind(val cell: Cell, val kind: PieceKind.ID)

/// Both armies, as tiles and pieces.
internal fun Setup.pieces(of: List<PieceKind>, on: BoardShape): List<PlacedPiece> {
  val army = Setup.parse(white, of, on)
  return army.map { PlacedPiece(it.cell, Piece(Side.white, it.kind)) } + army.map { placed ->
    val cell = on.cell(at = black.apply(to = on.coordinate(of = placed.cell)))
      ?: error("${on.name(of = placed.cell)} has no mirror image")
    PlacedPiece(cell, Piece(Side.black, placed.kind))
  }
}

/// Reads a list like `"Kg1 Qe1"`.
internal fun Setup.Companion.parse(text: String, kinds: List<PieceKind>, board: BoardShape): List<PlacedKind> =
  text.split(' ').filter { it.isNotEmpty() }.map { word ->
    val kind = kinds.firstOrNull { it.letter == word[0] }
    val cell = board.cell(named = word.drop(1))
    if (kind == null || cell == null) error("$word is not a piece on a tile")
    PlacedKind(cell, kind.id)
  }
