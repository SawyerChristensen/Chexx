package com.owlorchard.hexchess

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.max
import kotlinx.coroutines.delay

/// What a game says of a player, at the right of their bar, where chess.com has the clock: lit for
/// the side to move, as chess.com lights the clock of the side whose time runs. Beside a name too
/// long to fit whole with it, it is in the corner the board leaves empty next to the bar instead
/// (`PlayerBarLayout`). The view half of the Swift's `PlayerNote.swift`; its kinds are
/// `PlayerNote.kt`'s.
///
/// Its room, which the bar lays out by, is kept for the notes that come and go with the moves, and
/// in the large panel for every note the game may come to show. A note wider than its room takes
/// what more the bar leaves it beside the name, and where that is too little says less: the score
/// without how the game ended, which the game-over card says, and a draw offered over two lines.
/// So nothing on the bar moves when a draw is offered or the game ends, and the board beside the
/// large panel does not either (Sawyer, December 2026: the board moved left at a resignation).
///
/// - `turn`: What it says at each of the player's turns: `yourTurn` for whoever plays on this
///   device, `thinking` for the CPU, `waiting` for someone elsewhere. Room is kept for it, and for
///   check.
/// - `later`: What else it may come to say in this game, which the large panel keeps room for too:
///   a resignation, a draw offered or agreed, a partner gone.
@Composable
fun PlayerNote(kind: PlayerNote.Kind, turn: PlayerNote.Kind, later: List<PlayerNote.Kind> = emptyList(), modifier: Modifier = Modifier) {
  // In the large panel, where the bar is larger.
  val isLarge = LocalBoardPageArrangement.current == BoardPageArrangement.panel
  // The room for a turn's note is kept whether one shows or not, so that the name beside it is
  // the same at every move: it made room for "Your turn" and took it back, shrinking and cut
  // short, then whole again, at every move (Sawyer, December 2026).
  //
  // Asked how wide it would be, as wide as its room, which the bar lays out by; offered more, as
  // wide as the note needs, up to what is offered, and never narrower than its room.
  Layout(
    content = {
      // As wide as the widest note this player's bar keeps room for, and drawn nowhere.
      Box(Modifier.alpha(0f).clearAndSetSemantics {}) {
        Drawn(if (turn == PlayerNote.Kind.thinking || turn == PlayerNote.Kind.waiting) turn else PlayerNote.Kind.yourTurn, isLarge, still = true)
        Drawn(PlayerNote.Kind.check, isLarge, still = true)
        if (isLarge) later.forEach { Drawn(it, isLarge, still = true) }
      }
      Crossfade(kind, animationSpec = tween(200), label = "note", modifier = Modifier.testTag(A11y.Game.status)) {
        Box(contentAlignment = Alignment.CenterEnd) { Drawn(it, isLarge) }
      }
    },
    modifier = modifier,
  ) { measurables, constraints ->
    val room = measurables[0].measure(Constraints(maxWidth = constraints.maxWidth))
    if (!constraints.hasBoundedWidth) return@Layout layout(room.width, room.height) {}
    val note = measurables[1].measure(Constraints(maxWidth = constraints.maxWidth))
    val width = max(room.width, note.width)
    val height = max(room.height, note.height)
    layout(width, height) { note.place(width - note.width, (height - note.height) / 2) }
  }
}

@Composable
private fun Drawn(kind: PlayerNote.Kind, isLarge: Boolean, still: Boolean = false) {
  val theme = LocalAppTheme.current
  val words = GameColors.words()
  val track = GameColors.track()
  val onAccent = GameColors.onAccent()
  when (kind) {
    PlayerNote.Kind.none -> {}
    PlayerNote.Kind.yourTurn -> Pill(L("Your turn"), words = onAccent, fill = theme.accent, isLarge = isLarge)
    PlayerNote.Kind.thinking -> Pill(L("Thinking"), words = words, fill = track, isLarge = isLarge, dots = if (still) 3 else dots())
    PlayerNote.Kind.waiting -> Pill(L("Waiting"), words = words, fill = track, isLarge = isLarge, dots = if (still) 3 else dots())
    PlayerNote.Kind.check -> Pill(L("Check!"), words = Color.White, fill = SystemColors.red(GameColors.isDark()), isLarge = isLarge)
    PlayerNote.Kind.left -> Aside(L("Your opponent left"), isLarge, lines = 2)
    PlayerNote.Kind.drawOffered -> FirstThatFits(
      { Pill(L("Draw offered"), words = words, fill = track, isLarge = isLarge) },
      { Aside(L("Draw offered"), isLarge, lines = 2) })
    is PlayerNote.Kind.score -> {
      val scorePill = @Composable {
        Pill(
          kind.score, words = if (kind.won) onAccent else SystemColors.label(GameColors.isDark()),
          fill = if (kind.won) theme.accent else track, isLarge = isLarge)
      }
      val how = kind.how
      if (how == null) {
        scorePill()
      } else {
        FirstThatFits(
          {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
              Aside(how.words, isLarge)
              scorePill()
            }
          },
          scorePill)
      }
    }
  }
}

/// One, two and three dots, over and over.
@Composable
private fun dots(): Int {
  val dots by produceState(0) {
    while (true) {
      delay(300)
      value = (value + 1) % 4
    }
  }
  return dots
}

/// A note on the hexagon-ended shape, a point at each end. With `dots`, the words then that many
/// dots, room kept for all three, so the pill keeps its width as they come and go.
@Composable
private fun Pill(text: String, words: Color, fill: Color, isLarge: Boolean, dots: Int? = null) {
  val height = if (isLarge) 36 else 30
  val size = if (isLarge) 17.0 else 15.0
  val style = GameLettering.serif(size, FontWeight.SemiBold, words, monospacedDigit = true)
  Row(
    Modifier
      .height(height.dp)
      .defaultMinSize(minWidth = (height * 1.5).dp)
      .background(fill, HexagonEdgeRectangleShape())
      .padding(horizontal = (height / 2).dp),
    horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
  ) {
    BasicText(
      text, style = style, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
      autoSize = TextAutoSize.StepBased(minFontSize = (size * 0.7).sp, maxFontSize = size.sp, stepSize = 0.5.sp),
      modifier = Modifier.weight(1f, fill = false))
    if (dots != null) {
      Box {
        BasicText("...", style = style.copy(color = Color.Transparent), maxLines = 1)
        BasicText(".".repeat(dots), style = style, maxLines = 1)
      }
    }
  }
}

/// Words with no pill round them: what has happened, where a pill says what is happening.
@Composable
private fun Aside(text: String, isLarge: Boolean, lines: Int = 1) {
  val size = if (isLarge) 15.0 else 13.0
  BasicText(
    text, style = GameLettering.serif(size, color = SystemColors.secondaryLabel(GameColors.isDark())).copy(textAlign = TextAlign.End),
    maxLines = lines, softWrap = lines > 1, overflow = TextOverflow.Ellipsis,
    autoSize = TextAutoSize.StepBased(minFontSize = (size * 0.7).sp, maxFontSize = size.sp, stepSize = 0.5.sp))
}

/// The first of the two that fits the width offered, else the second (`ViewThatFits(in: .horizontal)`).
@Composable
private fun FirstThatFits(first: @Composable () -> Unit, second: @Composable () -> Unit) {
  Layout(content = { Box { first() }; Box { second() } }) { measurables, constraints ->
    val fits = !constraints.hasBoundedWidth || measurables[0].maxIntrinsicWidth(Constraints.Infinity) <= constraints.maxWidth
    val shown = measurables[if (fits) 0 else 1].measure(Constraints(maxWidth = constraints.maxWidth))
    layout(shown.width, shown.height) { shown.place(0, 0) }
  }
}
