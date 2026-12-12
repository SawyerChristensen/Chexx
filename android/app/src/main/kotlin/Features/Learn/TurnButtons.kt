package com.owlorchard.hexchess

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlin.math.max

/// The way back a page and the way on, at the foot of the book level with the page numbers and in
/// line with the outer edges of the text, as Books shows arrows at the sides of a page: they tell a
/// reader new to the tab that its pages turn, and turn them for one who would rather tap than
/// swipe. At the first page there is no way back, at the last no way on.
@Composable
fun TurnButtons(
  geometry: BookGeometry,
  /// The first page on screen.
  bookmark: Int,
  modifier: Modifier = Modifier,
  /// Asks the reader to turn to a page, as the table of contents does.
  turn: (RulesPage) -> Unit,
) {
  val slots = geometry.slots
  val leading = (slots.firstOrNull()?.minX ?: 0.0) - TurnButton.inset
  val trailing = (slots.lastOrNull()?.maxX ?: geometry.size.width) + TurnButton.inset
  Box(modifier = modifier.fillMaxSize(), contentAlignment = Alignment.BottomStart) {
    Row(
      modifier = Modifier
        // Level with the page numbers at the foot of the pages (`RulesPageView`).
        .offset(y = (TurnButton.size / 2 - BookGeometry.bottomMargin - 10).dp)
        .padding(start = max(leading, 0.0).dp)
        .width(max(trailing - leading, 2 * TurnButton.size).dp),
      horizontalArrangement = Arrangement.SpaceBetween,
    ) {
      TurnButton(way = TurnButton.Way.back, geometry = geometry, bookmark = bookmark, turn = turn)
      TurnButton(way = TurnButton.Way.on, geometry = geometry, bookmark = bookmark, turn = turn)
    }
  }
}

/// The way back a page or the way on: one of `TurnButtons`. A bare chevron in the accent colour,
/// gone where there is nowhere to go.
// ANDROID: the arrow keys of an iPad's keyboard turn the Swift's; here nothing holds the
// keyboard's focus to hear them.
@Composable
fun TurnButton(
  way: TurnButton.Way,
  geometry: BookGeometry,
  /// The first page on screen.
  bookmark: Int,
  modifier: Modifier = Modifier,
  /// Asks the reader to turn to a page, as the table of contents does.
  turn: (RulesPage) -> Unit,
) {
  val step = if (way == TurnButton.Way.back) -1 else 1
  /// The first page on screen after the turn: a page on or back, as the reader slides
  /// (`BookReader`).
  val page = geometry.firstPage(sliding = step, from = bookmark)?.let { RulesPage.allCases.getOrNull(it) }
  val leadsNowhere = page == null
  val shown by animateFloatAsState(if (leadsNowhere) 0f else 1f, animationSpec = Animation.smooth.spec(), label = "turn")

  val systemName = if (way == TurnButton.Way.back) "chevron.backward" else "chevron.forward"
  val title = if (way == TurnButton.Way.back) L("Previous Page") else L("Next Page")
  val identifier = if (way == TurnButton.Way.back) A11y.Learn.previousPage else A11y.Learn.nextPage

  // Wide and tall enough for a finger, though the chevron is small.
  val pressed = if (page != null) {
    Modifier.testTag(identifier).plainButton { turn(page) }.semantics { contentDescription = title }
  } else {
    // Nor does TalkBack come upon it, and what is under it takes the touch.
    Modifier.clearAndSetSemantics {}
  }
  Box(modifier = modifier.size(TurnButton.size.dp).alpha(shown).then(pressed), contentAlignment = Alignment.Center) {
    Symbol(
      systemName, size = PhoneType.body.size * LocalDensity.current.fontScale,
      color = LocalAppTheme.current.accent, weight = Font.Weight.semibold,
    )
  }
}

object TurnButton {
  enum class Way { back, on }

  /// Wide and tall enough for a finger, though the chevron is small.
  const val size: Double = 44.0

  /// How far a button at the foot of the pages reaches past the text, so that the chevron in its
  /// middle, some 12 points wide, lines up with the text's edge.
  const val inset: Double = (size - 12) / 2
}
