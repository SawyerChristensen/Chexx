package com.owlorchard.hexchess

/// What has happened so far in a game. Only a function of its moves.
class GameTally private constructor(
  visited: Set<Cell>, private val promotions: IntArray, private val checks: IntArray,
  private val occurrences: HashMap<ULong, Int>,
) {
  /// Tiles a piece has landed on.
  var visited: Set<Cell> = visited
    private set

  internal constructor(start: Position) : this(emptySet(), IntArray(2), IntArray(2), hashMapOf(start.hash to 1))

  /// ANDROID: the Swift's is a value, copied when a game is.
  internal fun copy(): GameTally = GameTally(visited, promotions.copyOf(), checks.copyOf(), HashMap(occurrences))

  fun promotions(by: Side): Int = promotions[by.rawValue]

  /// Not counting checkmate.
  fun timesInCheck(side: Side): Int = checks[side.rawValue]

  /// How often this position has occurred.
  fun occurrences(of: Position): Int = occurrences[of.hash] ?: 0

  internal fun add(record: MoveRecord, reaching: Position) {
    visited = visited + record.move.to
    if (record.move.promotion != null) promotions[record.piece.side.rawValue] += 1
    if (record.isCheck && !record.isCheckmate) checks[reaching.sideToMove.rawValue] += 1

    // After a capture or pawn move, no earlier position can come back.
    if (reaching.quietPlies == 0) occurrences.clear()
    occurrences[reaching.hash] = (occurrences[reaching.hash] ?: 0) + 1
  }
}
