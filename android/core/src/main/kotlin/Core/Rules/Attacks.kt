package com.owlorchard.hexchess

/// Whether the side that just moved left its own king to be captured.
val Board.leftKingInCheck: Boolean get() = isAttacked(royalCell(of = side xor 1), by = side)

val Board.isInCheck: Boolean get() = isAttacked(royalCell(of = side), by = side xor 1)

fun Board.isAttacked(cell: Int, by: Int): Boolean {
  if (cell == noCell) return false
  val rules = rules
  val cells = cells

  val starts = rules.rays.starts
  val tiles = rules.rays.values
  val seenFrom = rules.slidesSeenFrom
  val firstRay = cell * rules.directionCount
  for (direction in 0 until rules.directionCount) {
    var index = starts[firstRay + direction]
    val end = starts[firstRay + direction + 1]
    while (index < end) {
      val code = cells[tiles[index]]
      if (code != 0) {
        if (code shr 4 == by && seenFrom[code] and (1 shl direction) != 0) return true
        break
      }
      index += 1
    }
  }

  val steppers = rules.steppers
  val stepsTo = rules.stepsTo
  val firstRow = cell
  val count = rules.cellCount
  for (stepper in steppers.starts[by] until steppers.starts[by + 1]) {
    val code = steppers.values[stepper]
    val row = code * count + firstRow
    var index = stepsTo.starts[row]
    val end = stepsTo.starts[row + 1]
    while (index < end) {
      if (cells[stepsTo.values[index]] == code) return true
      index += 1
    }
  }
  return false
}

/// Every piece attacking a cell.
internal fun Board.attackers(of: Int, by: Int): List<Int> {
  if (of == noCell) return emptyList()
  val result = ArrayList<Int>()

  val firstRay = of * rules.directionCount
  for (direction in 0 until rules.directionCount) {
    val tile = rules.rays[firstRay + direction].firstOrNull { cells[it] != 0 } ?: continue
    val code = cells[tile]
    if (code.codeSide == by && rules.slidesSeenFrom[code] and (1 shl direction) != 0) result.add(tile)
  }

  for (code in rules.steppers[by]) {
    for (tile in rules.stepsTo[rules.row(code, of)]) if (cells[tile] == code) result.add(tile)
  }
  return result.sorted()
}
