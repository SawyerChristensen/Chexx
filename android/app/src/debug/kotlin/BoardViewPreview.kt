package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

// The board, to look at: `tools/preview.sh BoardViewPreviewKt.BoardBeigePreview /tmp/board.png 900`.

/// A page with a board on it, in `theme`.
@Composable
private fun Page(theme: AppTheme, content: @Composable () -> Unit) {
  // A preview has no application: the pieces' pictures are read through its own context.
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    CompositionLocalProvider(LocalAppTheme provides theme) {
      Box(Modifier.width(400.dp).background(MaterialTheme.colorScheme.background).padding(vertical = 24.dp)) { content() }
    }
  }
}

/// The starting position in each theme, with its coordinates.
@Preview
@Composable
fun BoardBeigePreview() = Page(AppTheme.beige) { BoardView(game = Game(Variant.glinski), showsCoordinates = true, onMove = {}) }

@Preview
@Composable
fun BoardGreenPreview() = Page(AppTheme.green) { BoardView(game = Game(Variant.glinski), showsCoordinates = true, onMove = {}) }

@Preview
@Composable
fun BoardBluePreview() = Page(AppTheme.blue) { BoardView(game = Game(Variant.glinski), showsCoordinates = true, onMove = {}) }

/// Seen from Black's side, in dark mode: the coordinates over the board and down its right.
@Preview(uiMode = android.content.res.Configuration.UI_MODE_NIGHT_YES)
@Composable
fun BoardBlackSidePreview() = Page(AppTheme.beige) {
  BoardView(game = Game(Variant.glinski), orientation = Side.black, showsCoordinates = true, onMove = {})
}

/// A piece picked up, with a dot on each tile it may go to and a glow round each piece it may
/// take: the board's own layers, since which piece is picked up is the board's own to know.
@Preview
@Composable
fun BoardPickedUpPreview() = Page(AppTheme.beige) {
  val variant = Variant.glinski
  val board = variant.board
  // A queen out in the open, among pawns of both sides and one she may take, and a pawn a step from its end.
  val game = remember {
    Game(variant, from = Position(variant, white = "Kg1 Qf6 Pe4 Pg4 Pc7", black = "Kg10 Pf9 Pc6 Ni6 Bd8"))
  }
  val lifted = board.cell(named = "f6")!!
  val moves = game.position.legalMoves(from = lifted)
  BoxWithConstraints(Modifier.aspectRatio(BoardLayout.aspectRatio(of = board).toFloat())) {
    val layout = BoardLayout(board, fitting = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble()))
    val pieces = game.placedPieces
    Box(Modifier.fillMaxSize()) {
      BoardTiles(board = board, layout = layout)
      BoardTint(tiles = listOf(board.cell(named = "f3")!!, lifted), color = LocalAppTheme.current.lastMove, layout = layout)
      BoardCoordinates(board = board, layout = layout, turn = { 0f })
      BoardTargets(
        tiles = moves.map { it.to }.distinct() + board.cell(named = "c8")!!, occupied = pieces.map { it.cell }.toSet(),
        promotions = setOf(board.cell(named = "c8")!!), turn = { 0f }, layout = layout,
      )
      BoardPieces(
        pieces = pieces, variant = variant, layout = layout, lifted = lifted,
        takeable = moves.map { it.to }.filter { game.position[it] != null }.toSet(), lastMovedTo = lifted, hint = null,
        toppled = null, turn = { 0f }, drag = DragTracker(), reducesMotion = true, dark = isSystemInDarkTheme(),
      )
    }
  }
}

/// A checkmate: the king on its side on a red tile.
@Preview
@Composable
fun BoardCheckmatePreview() = Page(AppTheme.green) {
  BoardView(game = remember { matedGame() }, showsCoordinates = true, onMove = {})
}

/// A check: the checking piece's tile glows.
@Preview
@Composable
fun BoardCheckPreview() = Page(AppTheme.blue) {
  val variant = Variant.glinski
  BoardView(
    game = remember { Game(variant, from = Position(variant, white = "Kg1 Qf6", black = "Kf10 Pc6", sideToMove = Side.black)) },
    lowMotion = true, onMove = {},
  )
}

/// Black's king in the top corner, mated by two queens: the first such position found.
private fun matedGame(): Game {
  val variant = Variant.glinski
  val names = variant.board.allCells.map { variant.board.name(of = it) }
  for (first in names) {
    for (second in names) {
      if (first >= second || first == "f11" || second == "f11" || first == "a1" || second == "a1") continue
      val game = try {
        Game(variant, from = Position(variant, white = "Ka1 Q$first Q$second", black = "Kf11 Pb7", sideToMove = Side.black))
      } catch (_: Exception) {
        continue
      }
      if (game.outcome is Outcome.checkmate) return game
    }
  }
  return Game(variant)
}

/// What a pawn becomes, asked over the board.
@Preview
@Composable
fun PromotionPickerPreview() = Page(AppTheme.beige) {
  val variant = Variant.glinski
  val board = variant.board
  val game = remember { Game(variant, from = Position(variant, white = "Kg1 Pc7", black = "Kg10")) }
  Box(Modifier.aspectRatio(BoardLayout.aspectRatio(of = board).toFloat())) {
    BoardView(game = game, onMove = {})
    PromotionPicker(
      moves = game.position.legalMoves(from = board.cell(named = "c7")!!), side = Side.white, variant = variant, choose = {}, cancel = {},
    )
  }
}

/// A Learn board: a knight alone, every tile it may go to lit.
@Preview
@Composable
fun LessonBoardPreview() = Page(AppTheme.beige) { LessonBoard(PieceKind.ID.knight) }

/// The pawn's Learn board: two pawns, in the green theme.
@Preview
@Composable
fun LessonPawnsPreview() = Page(AppTheme.green) { LessonBoard(PieceKind.ID.pawn) }
