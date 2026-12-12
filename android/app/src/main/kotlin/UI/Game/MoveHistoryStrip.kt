package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextGeometricTransform
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/// The bar's height (`MoveHistoryStrip.height`).
object MoveHistoryStrip {
  const val height = 36.0
}

/// The moves so far, in a bar across the top of a game, one "1. f5 f6" entry per full move, as
/// chess.com has it: from the left, the move on the board marked. Once they fill the bar, the
/// newest stays at the right and the oldest are pushed off the left, fading out at that edge.
/// Swiping right brings them back, and a tap on a move shows the board as it stood after it.
/// Until the first move the bar has the game's name in it, which fades out as that move arrives.
///
/// - `title`: What the empty bar says: the game's name.
/// - `shownPly`: How many of the moves the board shows played: all of them, unless the player has
///   stepped back.
/// - `track`: The pale accent the bar is filled with.
/// - `wordsOnAccent`: The words on the move the board shows, which is filled with the accent.
/// - `isPanel`: A panel with round corners, beside or over something; else it runs from edge to
///   edge.
/// - `show`: Shows the board after that many moves.
@Composable
fun MoveHistoryStrip(
  title: String, moves: List<String>, shownPly: Int, track: Color, wordsOnAccent: Color, isPanel: Boolean = false,
  show: (Int) -> Unit, modifier: Modifier = Modifier,
) {
  val pairs = remember(moves) { moves.chunked(2) }
  val list = rememberLazyListState()
  // Edge to edge, as far in from the edges as the top bar's buttons over it.
  val margin = if (isPanel) 12.dp else 16.dp
  val isDark = isSystemInDarkTheme()
  val primary = SystemColors.label(isDark)
  val secondary = SystemColors.secondaryLabel(isDark)
  val accent = LocalAppTheme.current.accent
  val words = GameLettering.serif(15.0, color = primary, monospacedDigit = true)

  // The newest move stays in sight, and stepping through the game keeps the move shown in sight.
  LaunchedEffect(moves.size) { if (pairs.isNotEmpty()) list.animateScrollToItem(pairs.size) }
  // The bar changed width (a window resized, a foldable folded or unfolded): the newest again.
  val viewport by remember { derivedStateOf { list.layoutInfo.viewportSize.width } }
  LaunchedEffect(viewport) { if (pairs.isNotEmpty() && shownPly >= moves.size) list.scrollToItem(pairs.size) }
  LaunchedEffect(shownPly) {
    if (pairs.isEmpty()) return@LaunchedEffect
    if (shownPly >= moves.size) {
      list.animateScrollToItem(pairs.size)
    } else {
      val middle = list.layoutInfo.viewportSize.width / 2
      list.animateScrollToItem(maxOf((shownPly + 1) / 2 - 1, 0), scrollOffset = -middle + middle / 4)
    }
  }
  // Once the moves no longer fit: clear at the left edge, the moves there fading in over the
  // first quarter.
  val fade by animateFloatAsState(if (list.canScrollBackward) 1f else 0f, label = "fade")

  Box(
    modifier
      .fillMaxWidth()
      .height(MoveHistoryStrip.height.dp)
      .clip(RoundedCornerShape(if (isPanel) 10.dp else 0.dp))
      .background(track)
      // One element whose value is every move, so TalkBack reads the game in one go and a UI
      // test can wait for a move without scrolling to it.
      .clearAndSetSemantics {
        testTag = A11y.Game.moveHistory
        stateDescription = moves.joinToString(" ")
      },
    contentAlignment = Alignment.Center,
  ) {
    LazyRow(
      state = list, verticalAlignment = Alignment.CenterVertically,
      horizontalArrangement = Arrangement.spacedBy(8.dp), contentPadding = PaddingValues(start = margin),
      modifier = Modifier
        .fillMaxSize()
        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
          drawContent()
          if (fade > 0f) {
            drawRect(
              Brush.horizontalGradient(0f to Color.Black.copy(alpha = 1f - fade), 0.25f to Color.Black),
              blendMode = BlendMode.DstIn)
          }
        },
    ) {
      items(pairs.size, key = { it }) { index ->
        val pair = pairs[index]
        Row(horizontalArrangement = Arrangement.spacedBy(1.dp), verticalAlignment = Alignment.CenterVertically) {
          Text("${index + 1}.", style = words, color = secondary, modifier = Modifier.padding(end = 2.dp))
          StripMove(pair[0], ply = index * 2 + 1, shownPly, words, wordsOnAccent, accent, show)
          if (pair.size > 1) StripMove(pair[1], ply = index * 2 + 2, shownPly, words, wordsOnAccent, accent, show)
        }
      }
      // The right margin, which the bar scrolls to: scrolled to the newest move instead, that
      // would sit against the edge.
      item(key = "end") { Spacer(Modifier.width(margin - 8.dp).height(1.dp)) }
    }
    AnimatedVisibility(visible = moves.isEmpty(), enter = fadeIn(tween(350)), exit = fadeOut(tween(350))) {
      GameLettering.SmallCaps(title, size = 15.0, color = secondary, modifier = Modifier.padding(horizontal = margin))
    }
  }
}

/// A move, which a tap shows on the board; the one the board shows on a filled accent capsule, as
/// chess.com marks it.
@Composable
private fun StripMove(notation: String, ply: Int, shownPly: Int, words: TextStyle, wordsOnAccent: Color, accent: Color, show: (Int) -> Unit) {
  val isShown = ply == shownPly
  Text(
    notation, style = words, fontWeight = if (isShown) FontWeight.SemiBold else FontWeight.Normal,
    color = if (isShown) wordsOnAccent else words.color, maxLines = 1,
    modifier = Modifier
      .clip(RoundedCornerShape(percent = 50))
      .background(if (isShown) accent else Color.Transparent)
      .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { show(ply) }
      .padding(horizontal = 7.dp, vertical = 3.dp),
  )
}

/// A game's lettering: the serif (`design: .serif`), in lines as tall as the iPhone stands them.
/// Android's serif stands a line taller than New York does at the same size, and a bar or a card
/// laid out by its words came out taller than the Swift's: a line here is 1.2 of its size, as
/// there.
// ANDROID: no Swift original: `Font.phone(_:design:weight:)` and `.smallCaps()` do this there.
object GameLettering {
  fun serif(size: Double, weight: FontWeight = FontWeight.Normal, color: Color = Color.Unspecified, monospacedDigit: Boolean = false): TextStyle =
    TextStyle(
      color = color, fontSize = size.sp, fontFamily = FontFamily.Serif, fontWeight = weight,
      fontFeatureSettings = if (monospacedDigit) "tnum" else null,
      lineHeight = (size * 1.2).sp,
      lineHeightStyle = LineHeightStyle(alignment = LineHeightStyle.Alignment.Center, trim = LineHeightStyle.Trim.None),
      platformStyle = PlatformTextStyle(includeFontPadding = false))

  /// How tall a small capital is, of a capital, and how much wider it is drawn than a capital
  /// made that small: New York's, measured. Android's serif has no small capitals of its own.
  private const val smallCapital = 0.8
  private const val smallCapitalWidth = 1.04f

  /// `text` in small capitals (`.smallCaps()`, which makes them of capitals and small letters
  /// alike): every letter a capital a size smaller. Whatever has no capitals, a figure or a
  /// script without them, is left as it is.
  fun smallCaps(text: String): AnnotatedString = buildAnnotatedString {
    val small = SpanStyle(fontSize = smallCapital.em, textGeometricTransform = TextGeometricTransform(scaleX = smallCapitalWidth))
    for (letter in text) {
      if (letter.isUpperCase() || letter.isLowerCase()) withStyle(small) { append(letter.uppercase()) } else append(letter)
    }
  }

  /// A game's name where its moves will be: one line in small capitals, a point apart, quiet, a
  /// little smaller where it would not fit.
  @Composable
  fun SmallCaps(text: String, size: Double, color: Color, modifier: Modifier = Modifier) {
    BasicText(
      smallCaps(text), modifier = modifier,
      style = serif(size, color = color).copy(letterSpacing = 1.sp, textAlign = TextAlign.Center),
      maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
      autoSize = TextAutoSize.StepBased(minFontSize = (size * 0.7).sp, maxFontSize = size.sp, stepSize = 0.5.sp))
  }
}
