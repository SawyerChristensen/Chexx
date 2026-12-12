package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/// The game's moves down the panel beside the board (`BoardPageArrangement.panel`, `narrowPanel`),
/// one row per full move, as a desktop chess app lists them: the move's number, White's move and
/// Black's, under the game's name. A phone has them in a bar across the top instead
/// (`MoveHistoryStrip`), and this marks them as that does: the move the board shows on a filled
/// accent capsule, and a tap on a move shows the board as it stood after it. In the narrow panel
/// (a foldable open) it is a size smaller, as the strip's words are. The newest move stays in
/// sight, and stepping through the game keeps the move shown in sight. It is only as tall as its
/// moves, down to as tall as it is given, and then scrolls (Sawyer, December 2026: as tall as the
/// panel from the first move, it was mostly empty).
///
/// - `track`: The pale accent the list is drawn on.
/// - `wordsOnAccent`: The words on the move the board shows, which is filled with the accent.
/// - `isNarrow`: In the narrow panel: a size smaller.
@Composable
fun MoveList(
  title: String, moves: List<String>, shownPly: Int, track: Color, wordsOnAccent: Color, isNarrow: Boolean = false,
  show: (Int) -> Unit, modifier: Modifier = Modifier,
) {
  val rowHeight = if (isNarrow) 30.dp else 34.dp
  // The width of the moves' numbers, enough for three digits and the point.
  val numberWidth = if (isNarrow) 34.dp else 48.dp
  val margin = if (isNarrow) 10.dp else 14.dp
  // Round a move, inside the capsule the one the board shows is on.
  val capsulePadding = if (isNarrow) 6.dp else 9.dp
  val pairs = remember(moves) { moves.chunked(2) }
  val list = rememberLazyListState()
  val isDark = GameColors.isDark()
  val primary = SystemColors.label(isDark)
  val secondary = SystemColors.secondaryLabel(isDark)
  val accent = LocalAppTheme.current.accent
  val words = GameLettering.serif(if (isNarrow) 15.0 else 17.0, color = primary, monospacedDigit = true)

  // From the top while they fit, and at the newest once they do not; the move the board shows in
  // sight: the newest at the foot, an earlier one in the middle.
  LaunchedEffect(moves.size, shownPly) {
    if (pairs.isEmpty()) return@LaunchedEffect
    if (shownPly >= moves.size) {
      list.animateScrollToItem(pairs.size)
    } else {
      list.animateScrollToItem(maxOf((shownPly + 1) / 2 - 1, 0), scrollOffset = -list.layoutInfo.viewportSize.height / 3)
    }
  }

  // The panel changed height (a window resized, a foldable folded or unfolded): the list kept its
  // old place, and the newest move stood half out of sight under its foot.
  val viewport by remember { derivedStateOf { list.layoutInfo.viewportSize.height } }
  LaunchedEffect(viewport) { if (pairs.isNotEmpty() && shownPly >= moves.size) list.scrollToItem(pairs.size) }

  Column(
    modifier
      .fillMaxWidth()
      .clip(RoundedCornerShape(12.dp))
      .background(track)
      // One element whose value is every move, as the strip is, so TalkBack reads the game in one
      // go.
      .clearAndSetSemantics {
        testTag = A11y.Game.moveHistory
        contentDescription = title
        stateDescription = moves.joinToString(" ")
      }
  ) {
    Box(Modifier.fillMaxWidth().height(rowHeight + 8.dp).padding(horizontal = margin), contentAlignment = Alignment.Center) {
      GameLettering.SmallCaps(title, size = 15.0, color = secondary)
    }
    HorizontalDivider(Modifier.padding(horizontal = margin), thickness = 0.5.dp, color = SystemColors.separator(isDark))
    LazyColumn(
      state = list, contentPadding = PaddingValues(top = 6.dp),
      modifier = Modifier.fillMaxWidth().heightIn(max = rowHeight * pairs.size + 12.dp),
    ) {
      items(pairs.size, key = { it }) { index ->
        val pair = pairs[index]
        Row(
          Modifier.fillMaxWidth().height(rowHeight).padding(horizontal = margin),
          horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically,
        ) {
          Text("${index + 1}.", style = words, color = secondary, modifier = Modifier.width(numberWidth))
          for (half in 0..1) {
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
              val ply = index * 2 + 1 + half
              if (half < pair.size) {
                val isShown = ply == shownPly
                // A move, which a tap shows on the board; the one the board shows on a filled
                // accent capsule.
                Text(
                  pair[half], style = words, fontWeight = if (isShown) FontWeight.SemiBold else FontWeight.Normal,
                  color = if (isShown) wordsOnAccent else primary, maxLines = 1,
                  modifier = Modifier
                    .clip(RoundedCornerShape(percent = 50))
                    .background(if (isShown) accent else Color.Transparent)
                    .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { show(ply) }
                    .padding(horizontal = capsulePadding, vertical = 3.dp),
                )
              }
            }
          }
        }
      }
      item(key = "end") { Box(Modifier.height(6.dp)) }
    }
  }
}
