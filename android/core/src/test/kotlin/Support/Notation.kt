// ANDROID: named apart from the rules' own `Notation.kt` (`Core/Game`), which is in the same
// package: two files of one name make one class of that name, and the test's would hide the app's.
@file:JvmName("TestNotationKt")

package com.owlorchard.hexchess

/// A move written as tile names, like "g4 g6" or "g9 g10 queen".
fun Variant.move(text: String): Move {
  val parts = text.split(' ').filter { it.isNotEmpty() }
  return Move(
    from = board.cell(named = parts[0])!!,
    to = board.cell(named = parts[1])!!,
    promotion = if (parts.size > 2) pieces.first { it.name == parts[2] }.id else null)
}

/// Plays moves written like `Variant.move`.
fun Game.playing(vararg moves: String): Game {
  var game = this
  for (move in moves) game = game.playing(variant.move(move)).game
  return game
}

/// Where the piece on a tile may go, as sorted tile names.
fun Position.destinations(variant: Variant, from: String): List<String> {
  val moves = legalMoves(from = variant.board.cell(named = from)!!)
  return moves.map { variant.board.name(of = it.to) }.toSet().sorted()
}
