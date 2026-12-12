package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/// Part 3's board: a game from the starting position, for the reader to play both sides of and
/// see how one goes (Sawyer, December 2026). Either side's pieces are picked up on its turn, as in
/// Pass & Play, but the board never turns: White stays at the foot, as on the pieces' boards
/// before it. Its dots, its last move's tint and its motion follow Settings, as a game's do. Only
/// the pieces that may move take a touch until one is picked up (`passesIdleTouches`): a swipe
/// that starts anywhere else on the board scrolls the column, as on the pieces' boards.
///
/// It is the page's alone: nothing is saved, earned, counted or played aloud, and the Learn tab
/// makes it again, from the start, once its page has left the screen (`LocalPageVisit`).
@Composable
fun PracticeBoard(modifier: Modifier = Modifier) {
  var game by remember { mutableStateOf(Game(Variant.glinski)) }

  val highlightEnabled by rememberSetting(SharedSetting.highlightEnabled)
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)

  BoardView(
    game = game, orientation = Side.white, movable = setOf(Side.white, Side.black),
    showsLegalMoves = highlightEnabled, lowMotion = lowMotionEnabled, passesIdleTouches = true,
    onMove = { move ->
      runCatching { game.playing(move).game }.getOrNull()?.let { game = it }
    },
    modifier = modifier,
  )
}
