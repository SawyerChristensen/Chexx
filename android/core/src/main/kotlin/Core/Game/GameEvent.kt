package com.owlorchard.hexchess

/// Something that happened in a game. Sounds, saves, achievements and network messages each react
/// to these; the rules know about none of them.
///
/// ANDROID: the cases keep the Swift's lower-case names. Their values without a label in the
/// Swift are `moved.record`, `check.side` and `ended.outcome`.
sealed interface GameEvent {
  data class moved(val record: MoveRecord) : GameEvent

  /// Not sent for checkmate, which is an ending.
  data class check(val side: Side, val from: List<Cell>) : GameEvent

  data class ended(val outcome: Outcome) : GameEvent
}
