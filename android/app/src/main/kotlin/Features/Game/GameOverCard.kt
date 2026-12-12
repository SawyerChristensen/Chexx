package com.owlorchard.hexchess

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow as elevationShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.sqrt

/// The card over the board when a game ends, as chess.com has it: who won and how, the two players
/// (their kings, or their photos) either side of the score, online what the game did to the
/// player's rating, and what to do next on the menu's own buttons: Rematch, where the same players
/// can start again, New Game, back to the menu page the game came from, and View Board, which
/// puts the card away to step back through the game. At its top corner, Share: the game's link
/// (`GameShare`), which a message shows as a picture of the finished board. A tap outside the
/// card puts it away, as View Board does, and the checkered flag under the board brings it back
/// (`GameControls`).
///
/// - `result`: For example "White wins by Checkmate!".
/// - `winner`: Null for a draw.
/// - `rating`: Online, what the game did to the player's rating; empty until the server has said,
///   and where no rating is at stake.
/// - `share`: What Share sends: the game's link. Null for a game no link carries, which has no
///   Share.
/// - `rematch`: Starts the game again with the same players. Null online and nearby, which have
///   no rematch.
/// - `newGame`: Out of the game, back to the menu page it was started from, to start another.
/// - `area`: ANDROID: where the card is over the whole window (`GameScreen`), how far in from the
///   window's edges the game's own place is. The dimming covers it all, bars included, and the
///   card stands in the middle of the game's place, as the iPhone's dimming ignores the safe area
///   and its card does not.
@Composable
fun GameOverCard(
  result: String,
  seats: GameSeats,
  variant: Variant,
  winner: Side?,
  rating: String,
  share: GameShare?,
  rematch: (() -> Unit)?,
  newGame: () -> Unit,
  close: () -> Unit,
  modifier: Modifier = Modifier,
  area: PaddingValues = PaddingValues(),
) {
  Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    Box(
      Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.3f))
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = close)
        .clearAndSetSemantics {})
    Card(result, seats, variant, winner, rating, share, rematch, newGame, close, Modifier.padding(area).padding(horizontal = 28.dp))
  }
}

@Composable
private fun Card(
  result: String, seats: GameSeats, variant: Variant, winner: Side?, rating: String, share: GameShare?,
  rematch: (() -> Unit)?, newGame: () -> Unit, close: () -> Unit, modifier: Modifier,
) {
  val shareAnchor = rememberShareAnchor()
  val theme = LocalAppTheme.current
  val isDark = GameColors.isDark()
  val shape = RoundedCornerShape(26.dp)
  Box(
    modifier.widthIn(max = 360.dp)
      // A tap on the card is not one outside it.
      .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {},
  ) {
    Box(Modifier.matchParentSize().cardShadow(shape).background(MenuBackground.raised(dark = isDark), shape))
    Column(
      Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 24.dp, bottom = 20.dp),
      verticalArrangement = Arrangement.spacedBy(18.dp), horizontalAlignment = Alignment.CenterHorizontally,
    ) {
      Column(verticalArrangement = Arrangement.spacedBy(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        BasicText(
          L("Game Over!").uppercase(),
          style = GameLettering.serif(15.0, FontWeight.SemiBold, theme.words(dark = isDark)).copy(letterSpacing = 1.2.sp, textAlign = TextAlign.Center))
        BasicText(
          result,
          style = GameLettering.serif(22.0, FontWeight.SemiBold, SystemColors.label(isDark)).copy(textAlign = TextAlign.Center),
          modifier = Modifier.testTag(A11y.GameOver.result).semantics { heading() })
      }
      Score(seats, variant, winner, theme.accent)
      if (rating.isNotEmpty()) {
        BasicText(rating, style = GameLettering.serif(15.0, color = SystemColors.secondaryLabel(isDark)).copy(textAlign = TextAlign.Center))
      }
      Buttons(rematch, newGame, close)
    }
    // At the card's top corner, level with "Game Over!", as chess.com has it: the game's link,
    // to the system's share sheet (`GameShare`).
    if (share != null) {
      Box(
        Modifier.align(Alignment.TopEnd).padding(top = 12.dp, end = 8.dp).size(44.dp)
          .testTag(A11y.GameOver.share).semantics { contentDescription = L("Share") }
          .gameRowPress { shareAnchor.open(share) },
        contentAlignment = Alignment.Center,
      ) { GameSymbol("square.and.arrow.up", size = 17.0, color = theme.accent) }
    }
  }
}

/// The card's shadow, which falls from the card and from everything on it, the buttons most of
/// all. Sawyer likes that (December 2026), and the Play pages' buttons have a lighter one of their
/// own. As wide as it was, but fainter: at 0.25 it was too dark (Sawyer, December 2026).
// ANDROID: a blurred shadow needs Android 12; before it, the system's own under the card alone.
private fun Modifier.cardShadow(card: RoundedCornerShape? = null): Modifier = when {
  Build.VERSION.SDK_INT >= 31 -> shadow(color = Color.Black.copy(alpha = 0.14f), radius = 24.0, y = 8.0)
  card != null -> elevationShadow(elevation = 16.dp, shape = card, clip = false)
  else -> this
}

/// The two players, White at the left, either side of the score.
@Composable
private fun Score(seats: GameSeats, variant: Variant, winner: Side?, accent: Color) {
  val scoreText = when (winner) {
    Side.white -> "1 – 0"
    Side.black -> "0 – 1"
    else -> "½ – ½"
  }
  // "1 – 0" is White's then Black's in every language, so the players keep their sides.
  CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
    // Room for the winner's crown, which stands over the row, clear of the headline.
    Row(Modifier.fillMaxWidth().padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
      Player(seats.white, variant, winner, accent)
      Box(Modifier.height((56 * sqrt(3.0) / 2).dp), contentAlignment = Alignment.Center) {
        BasicText(
          scoreText, style = GameLettering.serif(28.0, FontWeight.Bold, SystemColors.label(GameColors.isDark()), monospacedDigit = true),
          maxLines = 1, softWrap = false)
      }
      Player(seats.black, variant, winner, accent)
    }
  }
}

/// A player's picture, the winner's under a crown, and their name under it, a headline's size
/// (Sawyer, December 2026: at a footnote's, after their flags, they were minuscule): one line,
/// shrunk before it is cut short.
///
/// The name alone under the picture, and the flag that ends it (`Country.name`) on the picture's
/// lower corner, as a badge, rather than taking the name's room (Sawyer, December 2026).
@Composable
private fun RowScope.Player(seat: GameSeat, variant: Variant, winner: Side?, accent: Color) {
  val isDark = GameColors.isDark()
  val (name, flag) = Country.split(seat.name)
  Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Box(contentAlignment = Alignment.TopCenter) {
      SeatPortrait(seat = seat, variant = variant, width = 56.0, modifier = Modifier.cardShadow())
      if (seat.side == winner) {
        // 17 over the picture's top, in the room the iPhone's symbol takes, which is 3 taller
        // than the crown drawn in it.
        GameSymbol("crown.fill", size = 15.0, color = accent, modifier = Modifier.offset(y = (-17 + 1.5).dp).clearAndSetSemantics {})
      }
      if (flag != null) {
        // Off the hexagon's corner, over its slanted edge, on a photo; further in on a king,
        // whose foot fills the corner, so that it overlaps the king a little more than it hangs
        // off him (Sawyer, December 2026). Low on the corner, toward the name, but moved, not
        // laid out: the name stays put.
        val onKing = seat.photo == null
        BasicText(
          flag, style = CardFlag, maxLines = 1, softWrap = false,
          modifier = Modifier.align(Alignment.BottomEnd).offset(x = if (onKing) (-1).dp else 5.dp, y = if (onKing) 6.dp else 8.dp).clearAndSetSemantics {})
      }
    }
    BasicText(
      name,
      style = GameLettering.serif(17.0, FontWeight.SemiBold, if (seat.side == winner) SystemColors.label(isDark) else SystemColors.secondaryLabel(isDark))
        .copy(textAlign = TextAlign.Center),
      maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
      // Shrunk only for its width: its line keeps its height.
      autoSize = TextAutoSize.StepBased(minFontSize = (17 * 0.7).sp, maxFontSize = 17.sp, stepSize = 0.5.sp),
      modifier = Modifier
        // A little wider than its column, under the score, which has nothing under it, and
        // toward the card's edge: room the column does not count, so the two names never push
        // the score or the pictures about.
        .wider(by = 12.dp)
        // TalkBack hears the flag with the name, as the bars say it.
        .clearAndSetSemantics { contentDescription = seat.name })
  }
}

/// The flag on a player's picture: the system's lettering, 20 points (`.font(.system(size: 20))`).
private val CardFlag = TextStyle(
  fontSize = 20.sp, lineHeight = 24.sp,
  lineHeightStyle = LineHeightStyle(alignment = LineHeightStyle.Alignment.Center, trim = LineHeightStyle.Trim.None),
  platformStyle = PlatformTextStyle(includeFontPadding = false))

/// The Swift's `.padding(.horizontal, -by)`: what it is put on may be `by` wider at each side than
/// the room it is offered, and is laid out as if it were not.
private fun Modifier.wider(by: Dp): Modifier = layout { measurable, constraints ->
  val extra = 2 * by.roundToPx()
  val placeable = measurable.measure(
    if (constraints.hasBoundedWidth) constraints.copy(maxWidth = constraints.maxWidth + extra) else constraints)
  val width = (placeable.width - extra).coerceIn(constraints.minWidth, constraints.maxWidth)
  layout(width, placeable.height) { placeable.place((width - placeable.width) / 2, 0) }
}

/// One filled button, the thing to do next, over the rest, outlined: a pair, as a Play page has
/// under its featured button, or where there is no rematch New Game alone.
@Composable
private fun Buttons(rematch: (() -> Unit)?, newGame: () -> Unit, close: () -> Unit) {
  // The menu's buttons, a little smaller than on a page of their own, and on the card's grey.
  CompositionLocalProvider(LocalMenuScale provides 0.8, LocalMenuIsRaised provides true) {
    Column(Modifier.fillMaxWidth().padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
      if (rematch != null) {
        CardButton(L("Rematch"), MenuButtonLabel.Style.filled, A11y.GameOver.rematch) {
          rematch()
          close()
        }
        MenuPair {
          CardButton(L("New Game"), MenuButtonLabel.Style.outlined, A11y.GameOver.newGame, newGame)
          CardButton(L("View Board"), MenuButtonLabel.Style.outlined, A11y.GameOver.viewBoard, close)
        }
      } else {
        CardButton(L("View Board"), MenuButtonLabel.Style.filled, A11y.GameOver.viewBoard, close)
        CardButton(L("New Game"), MenuButtonLabel.Style.outlined, A11y.GameOver.newGame, newGame)
      }
    }
  }
}

@Composable
private fun CardButton(title: String, style: MenuButtonLabel.Style, identifier: String, action: () -> Unit) {
  // The filled one's words a size larger, as a Play page's featured button has them over its pair
  // (Sawyer, December 2026).
  MenuButtonLabel(
    title, size = if (style == MenuButtonLabel.Style.filled) MenuButtonLabel.Size.large else MenuButtonLabel.Size.regular, style = style,
    modifier = Modifier.cardShadow().testTag(identifier).gameRowPress(action = action))
}

/// For example "White wins by Checkmate!", by the scoring of `variant` (the Swift's `in:`); with
/// `naming`, the winner by name without their flag, "Sam wins by Checkmate!", since the card
/// under it shows the flag on their picture (Sawyer, December 2026).
fun Outcome.resultText(variant: Variant, naming: GameSeats? = null): String {
  // How the game ended, as the string catalogs name it (`Outcome.methodName`, `Strings.swift`).
  val method = L(
    when (this) {
      is Outcome.checkmate -> "Checkmate"
      is Outcome.stalemate -> "Stalemate"
      Outcome.quietMoveLimit -> "Fifty-Move Rule"
      Outcome.repetition -> "Threefold Repetition"
      is Outcome.resignation -> "Resignation"
      Outcome.agreement -> "Agreement"
    })
  // A draw has no winner, so it has a line of its own.
  val winner = variant.winner(of = this) ?: return L("Draw by %@!", method)
  return L("%@ wins by %@!", naming?.let { Country.split(it[winner].name).name } ?: GameSeats.name(of = winner), method)
}
