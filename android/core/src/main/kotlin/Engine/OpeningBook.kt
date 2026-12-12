package com.owlorchard.hexchess

import kotlin.math.abs

/// Replies for the first move of a game, when nearly every move is as good as another. They save
/// time and make games differ.
data class OpeningBook(
  /// White's choices.
  internal val openings: List<String>,
  /// Whether Black answers a pawn's first push with the same push on the same file.
  internal val mirrorsPawnPushes: Boolean,
) {
  companion object {
    private val books: Map<Variant.ID, OpeningBook> = mapOf(
      Variant.glinski.id to OpeningBook(
        openings = listOf("e4 e5", "e4 e6", "f5 f6", "g4 g5", "g4 g6"), mirrorsPawnPushes = true),
    )

    fun move(`for`: Game, using: SeededGenerator): Move? {
      val game = `for`
      val book = books[game.variant.id] ?: return null
      val legal = game.position.legalMoves()
      return when {
        game.moves.size == 0 && game.position == Position(game.variant) ->
          book.openings.mapNotNull { move(it, game.board) }.filter { legal.contains(it) }.randomElement(using = using)
        game.moves.size == 1 && book.mirrorsPawnPushes -> mirrored(game, legal)
        else -> null
      }
    }

    private fun move(text: String, board: BoardShape): Move? {
      val names = text.split(" ")
      val from = board.cell(named = names[0]) ?: return null
      val to = board.cell(named = names[1]) ?: return null
      return Move(from = from, to = to)
    }

    private fun mirrored(game: Game, legal: List<Move>): Move? {
      val last = game.lastMove ?: return null
      val isPawn = game.variant.rules.isPawn
      if (!isPawn[last.piece.code]) return null
      val board = game.board
      fun length(move: Move): Int = abs(board.rank(of = move.from) - board.rank(of = move.to))
      return legal.firstOrNull { move ->
        game.position[move.from]?.let { isPawn[it.code] } == true &&
          board.file(of = move.from) == board.file(of = last.move.from) &&
          board.file(of = move.to) == board.file(of = move.from) &&
          length(move) == length(last.move)
      }
    }
  }
}
