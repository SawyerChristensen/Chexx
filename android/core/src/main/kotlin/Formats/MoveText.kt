package com.owlorchard.hexchess

/// Moves as text, such as "e4-e6" or "g9-g10=queen". Works for any variant, and does not depend on
/// which moves are legal, so fixing a rule cannot change what an old game says.
///
/// The Swift's labels `for` and `in` are Kotlin's own words, so they are written in backticks:
/// ``MoveText.text(`for` = move, `in` = variant)``, or without names, `MoveText.text(move, variant)`.
object MoveText {
  fun text(`for`: Move, `in`: Variant): String {
    val move = `for`
    val variant = `in`
    val text = "${variant.board.name(of = move.from)}-${variant.board.name(of = move.to)}"
    val promotion = move.promotion ?: return text
    val kind = variant.pieces.firstOrNull { it.id == promotion } ?: return text
    return "$text=${kind.name}"
  }

  fun move(from: String, `in`: Variant): Move {
    val text = from
    val variant = `in`
    val parts = text.split("=")
    val tiles = parts[0].split("-")
    if (parts.size > 2 || tiles.size != 2) throw FormatError.unreadableMove(text)
    val origin = variant.board.cell(named = tiles[0]) ?: throw FormatError.unreadableMove(text)
    val to = variant.board.cell(named = tiles[1]) ?: throw FormatError.unreadableMove(text)
    if (parts.size != 2) return Move(from = origin, to = to)
    val kind = variant.pieces.firstOrNull { it.name == parts[1] } ?: throw FormatError.unreadableMove(text)
    return Move(from = origin, to = to, promotion = kind.id)
  }
}
