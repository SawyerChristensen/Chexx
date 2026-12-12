package com.owlorchard.hexchess

import kotlin.random.Random

/// Every position of a random game, the start included. (The Swift's draws from a
/// `SeededGenerator`; these tests ask only that a seed gives the same game each time.)
fun randomGame(seed: Long, plies: Int): List<Game> {
  val random = Random(seed)
  val games = mutableListOf(Game(Variant.glinski))
  while (games.size <= plies) {
    val game = games.last()
    if (game.outcome != null) break
    val moves = game.position.legalMoves()
    if (moves.isEmpty()) break
    games.add(game.playing(moves[random.nextInt(moves.size)]).game)
  }
  return games
}
