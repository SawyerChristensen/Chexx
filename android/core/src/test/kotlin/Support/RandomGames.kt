package com.owlorchard.hexchess

/// The games reached by playing random moves, start included.
fun Game.Companion.random(variant: Variant, seed: ULong, plies: Int, visit: (Game) -> Unit) {
  val random = SeededGenerator(seed = seed)
  var game = Game(variant)
  visit(game)
  for (ply in 0 until plies) {
    if (game.outcome != null) return
    val move = game.position.legalMoves().randomElement(using = random) ?: return
    game = game.playing(move).game
    visit(game)
  }
}
