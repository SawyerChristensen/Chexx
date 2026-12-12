package com.owlorchard.hexchess

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.HorizontalAlignmentLine
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlin.math.min
import kotlin.math.sqrt

/// The best three, side by side: first in the middle under a crown, second on its left and third on
/// its right, each in a hexagon of their medal's colour around their picture, which stays empty for
/// a player who has not moved to Play Games (or Game Center).
///
/// - Parameter entries: the best three, best first; fewer while the board is short.
/// - Parameter isPlaceholder: the board is still loading: the stand-ins are drawn greyed out, the
///   Swift's `redacted(reason: .placeholder)`.
@Composable
fun LeaderboardPodium(
  entries: List<LeaderboardEntry>,
  playerID: String?,
  ownPlaceIsVisible: MutableState<Boolean>,
  modifier: Modifier = Modifier,
  isPlaceholder: Boolean = false,
) {
  Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    for (rank in listOf(2, 1, 3)) {
      if (rank <= entries.size) {
        val entry = entries[rank - 1]
        val isYou = entry.id == playerID
        PodiumPlace(
          rank = rank, entry = entry, isYou = isYou, isPlaceholder = isPlaceholder,
          modifier = Modifier
            .weight(1f)
            .alignBy(PodiumName)
            .tracksVisibility(if (isYou) ownPlaceIsVisible else null),
        )
      } else {
        Spacer(Modifier.weight(1f))
      }
    }
  }
}

@Composable
private fun PodiumPlace(rank: Int, entry: LeaderboardEntry, isYou: Boolean, isPlaceholder: Boolean, modifier: Modifier = Modifier) {
  val medal = Medal.color(forPlace = rank)
  Column(
    modifier.semantics(mergeDescendants = true) {},
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(6.dp),
  ) {
    // Kept while the board loads, when everything else is greyed out.
    // ANDROID: the iPhone's is a crown, which Material does not have: its cup.
    if (rank == 1) InkedSymbol("crown.fill", reach = 26.0, color = medal)
    Medallion(rank = rank, entry = entry)
    ProfileText(
      Country.name(entry.name, withFlagOf = entry.country), Font.subheadline,
      modifier = Modifier.podiumNameLine().redacted(isPlaceholder),
      design = Font.Design.serif, weight = Font.Weight.semibold, alignment = TextAlign.Center,
      lineLimit = 1, minimumScaleFactor = 0.75,
    )
    if (isYou) YouTag()
    ProfileText(
      "${entry.elo}", if (rank == 1) Font.title2 else Font.title3,
      modifier = Modifier.redacted(isPlaceholder),
      design = Font.Design.serif, weight = Font.Weight.bold, lineLimit = 1, monospacedDigit = true,
    )
  }
}

/// A hexagon in the medal's colour, the player's picture in it, with the place on a smaller hexagon
/// over the bottom edge.
@Composable
private fun Medallion(rank: Int, entry: LeaderboardEntry) {
  val medal = Medal.color(forPlace = rank)
  val width = if (rank == 1) 108.0 else 86.0
  val height = width * sqrt(3.0) / 2
  // Room for the place, which hangs off the bottom.
  Box(Modifier.padding(bottom = 14.dp), contentAlignment = Alignment.BottomCenter) {
    Box(Modifier.size(width = width.dp, height = height.dp), contentAlignment = Alignment.Center) {
      Box(Modifier.matchParentSize().background(medal.opacity(0.18), FlatHexagon))
      // Inside the edge, which is drawn over it.
      if (entry.photo != null) PlayerAvatar(photo = entry.photo, width = width - 4)
      Canvas(Modifier.matchParentSize()) {
        inset(1.5.dp.toPx()) {
          drawOutline(FlatHexagon.createOutline(size, layoutDirection, this), color = medal, style = Stroke(width = 3.dp.toPx()))
        }
      }
    }
    Box(
      Modifier.offset(y = 14.dp).size(width = 32.dp, height = 28.dp).background(medal, FlatHexagon).clearAndSetSemantics {},
      contentAlignment = Alignment.Center,
    ) {
      ProfileText("$rank", Font.system(15.0, Font.Weight.bold, Font.Design.serif), color = Color(white = 0.12), lineLimit = 1)
    }
  }
}

/// The three names on the podium, on one line, whatever stands above and below them.
private val PodiumName = HorizontalAlignmentLine(::min)

private fun Modifier.podiumNameLine(): Modifier = layout { measurable, constraints ->
  val placeable = measurable.measure(constraints)
  layout(placeable.width, placeable.height, alignmentLines = mapOf(PodiumName to placeable[FirstBaseline])) {
    placeable.place(0, 0)
  }
}

/// Gold, silver and bronze, for the podium.
object Medal {
  fun color(forPlace: Int): Color = when (forPlace) {
    1 -> Color(red = 0.89, green = 0.70, blue = 0.22)
    2 -> Color(red = 0.66, green = 0.70, blue = 0.75)
    else -> Color(red = 0.77, green = 0.50, blue = 0.29)
  }
}

/// A regular hexagon, flat on top like the board's tiles, as large as fits.
val FlatHexagon: Shape = GenericShape { size, _ ->
  val radius = min(size.width / 2, size.height / sqrt(3f))
  val halfHeight = radius * sqrt(3f) / 2
  val x = size.width / 2
  val y = size.height / 2
  moveTo(x - radius, y)
  lineTo(x - radius / 2, y - halfHeight)
  lineTo(x + radius / 2, y - halfHeight)
  lineTo(x + radius, y)
  lineTo(x + radius / 2, y + halfHeight)
  lineTo(x - radius / 2, y + halfHeight)
  close()
}
