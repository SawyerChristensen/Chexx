package com.owlorchard.hexchess

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/// The height of the row under a player's bar, and of every button in it (`MoveSteps.height`).
object MoveSteps {
  const val height = 44.0
}

/// Back to the start of the game, a move back, a move on, and on to the newest move, as
/// chess.com's ‹ and › step through a game: four buttons on one track, in the row under the
/// player's bar. What they show is the caller's to keep: a board that shows an earlier move takes
/// none.
///
/// ANDROID: no keyboard arrows.
///
/// - `shownPly`: How many moves the board shows played.
/// - `count`: How many have been played.
/// - `track`: The pale accent the buttons stand on.
/// - `show`: Shows the board after that many moves.
@Composable
fun MoveSteps(shownPly: Int, count: Int, track: Color, show: (Int) -> Unit, modifier: Modifier = Modifier) {
  Row(modifier.height(MoveSteps.height.dp).background(track, HexagonEdgeRectangleShape())) {
    Step("backward.end.fill", L("First move"), A11y.Game.firstMove, isOn = shownPly > 0) { show(0) }
    Step("chevron.left", L("Previous move"), A11y.Game.previousMove, isOn = shownPly > 0) { show(shownPly - 1) }
    Step("chevron.right", L("Next move"), A11y.Game.nextMove, isOn = shownPly < count) { show(shownPly + 1) }
    Step("forward.end.fill", L("Latest move"), A11y.Game.newestMove, isOn = shownPly < count) { show(count) }
  }
}

@Composable
private fun RowScope.Step(symbol: String, label: String, identifier: String, isOn: Boolean, action: () -> Unit) {
  val words = LocalAppTheme.current.words(dark = isSystemInDarkTheme())
  // Right to left, back is to the right and points there, as on chess.com and Lichess in Arabic;
  // these symbols do not turn by themselves.
  val flips = LocalLayoutDirection.current == LayoutDirection.Rtl
  Box(
    Modifier
      .weight(1f)
      .fillMaxHeight()
      .testTag(identifier)
      .semantics { contentDescription = label }
      .gameRowPress(isOn = isOn, action = action),
    contentAlignment = Alignment.Center,
  ) {
    // Off, faint, and as a plain button that is off fainter again by half.
    GameSymbol(
      symbol, size = 17.0, color = words,
      modifier = Modifier.graphicsLayer { scaleX = if (flips) -1f else 1f }
        .alpha(if (isOn) 1f else 0.3f * PlainButtonStyle.disabledOpacity))
  }
}

/// One of the buttons before the steps, in the same row: what a game lets its players do to it
/// besides move, such as the flag that gives it up. A hexagon of its own, as wide as the picture
/// in the bar over it, so that the first stands right under that.
///
/// `symbol` is drawn in `LocalContentColor`: a `GameSymbol`, or words.
///
/// - `label`: What TalkBack calls it.
/// - `isLit`: Filled with the accent: something waits to be answered here.
@Composable
fun GameRowHexagon(
  label: String, identifier: String, width: Double, isOn: Boolean, isLit: Boolean = false, track: Color, wordsOnAccent: Color,
  action: () -> Unit, modifier: Modifier = Modifier, symbol: @Composable () -> Unit,
) {
  val theme = LocalAppTheme.current
  val words = theme.words(dark = isSystemInDarkTheme())
  val fill by animateColorAsState(if (isLit) theme.accent else track, tween(200), label = "lit")
  val content by animateColorAsState(if (isLit) wordsOnAccent else words, tween(200), label = "litWords")
  Box(
    modifier
      .width(width.dp)
      .height(MoveSteps.height.dp)
      .testTag(identifier)
      .semantics { contentDescription = label }
      // Off, the whole of it fades by half, as a plain button that is off does, its hexagon too.
      .alpha(if (isOn) 1f else PlainButtonStyle.disabledOpacity)
      .clip(HexagonEdgeRectangleShape())
      .gameRowPress(isOn = isOn, action = action)
      .background(fill),
    contentAlignment = Alignment.Center,
  ) {
    Box(Modifier.alpha(if (isOn) 1f else 0.3f)) {
      CompositionLocalProvider(LocalContentColor provides content) { symbol() }
    }
  }
}

/// One of the two answers the row turns into when a button in it asks "sure?": Cancel beside
/// Resign. They share the row's width: give each `Modifier.weight(1f)`.
@Composable
fun GameRowAnswer(title: String, identifier: String, fill: Color, words: Color, action: () -> Unit, modifier: Modifier = Modifier) {
  Box(
    modifier
      .height(MoveSteps.height.dp)
      .testTag(identifier)
      .clip(HexagonEdgeRectangleShape())
      .gameRowPress(isOn = true, action = action)
      .background(fill)
      .padding(horizontal = (MoveSteps.height / 2).dp),
    contentAlignment = Alignment.Center,
  ) {
    BasicText(
      title,
      style = GameLettering.serif(17.0, FontWeight.SemiBold, words).copy(textAlign = TextAlign.Center),
      maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
      autoSize = TextAutoSize.StepBased(minFontSize = (17 * 0.6).sp, maxFontSize = 17.sp, stepSize = 0.5.sp))
  }
}

/// A plain button of a game's (`.buttonStyle(.plain)`): it takes the press, and dims under the
/// finger as the iPhone's plain buttons do. Off, it takes none.
@Composable
fun Modifier.gameRowPress(isOn: Boolean = true, action: () -> Unit): Modifier {
  val interaction = remember { MutableInteractionSource() }
  val isPressed by interaction.collectIsPressedAsState()
  return this
    .graphicsLayer { alpha = if (isPressed && isOn) 0.5f else 1f }
    .clickable(interactionSource = interaction, indication = null, enabled = isOn, role = Role.Button, onClick = action)
}

/// The icons a game shows, by the names the Swift asks for, beside words of the font size the
/// Swift gives them: the row's arrow, flags and steps, the CPU's chip, the winner's cup and
/// Share. Each is one of Google's Material icons (`Symbols.vector`), its ink in the middle of the
/// room it takes.
// ANDROID: no Swift original. SF Symbols are Apple's; none is drawn here.
@Composable
fun GameSymbol(name: String, size: Double, modifier: Modifier = Modifier, color: Color = LocalContentColor.current) {
  InkedSymbol(name, reach = size * GameSymbols.reach(name), modifier = modifier, color = color)
}

private object GameSymbols {
  /// How large each is drawn beside words of a font's size: the longer side of its ink, in
  /// fractions of that size.
  fun reach(name: String): Double = when (name) {
    "chevron.left", "chevron.right" -> 0.85
    "backward.end.fill", "forward.end.fill" -> 0.85
    "arrow.uturn.backward", "square.and.arrow.up", "crown.fill" -> 1.15
    else -> 1.05
  }
}
