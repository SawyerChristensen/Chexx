package com.owlorchard.hexchess

import android.graphics.BitmapFactory
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlin.math.sqrt

/// Everyone below the podium, in one card with a hairline between rows. The player's own row is
/// tinted with the accent.
///
/// - Parameter entries: the whole board, best first; the list starts at fourth.
/// - Parameter ownRow: brings the player's own row into sight (`LeaderboardView`'s pinned place).
@Composable
fun LeaderboardList(
  entries: List<LeaderboardEntry>,
  playerID: String?,
  ownPlaceIsVisible: MutableState<Boolean>,
  modifier: Modifier = Modifier,
  ownRow: BringIntoViewRequester? = null,
  isPlaceholder: Boolean = false,
) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  Column(modifier.fillMaxWidth().clip(RoundedRectangle(18.0)).background(LeaderboardList.card(dark = dark))) {
    for (index in 3 until entries.size) {
      val entry = entries[index]
      val isYou = entry.id == playerID
      if (index > 3) {
        ProfileDivider(Modifier.padding(horizontal = 16.dp))
      }
      LeaderboardRow(
        rank = index + 1, entry = entry, isYou = isYou, isPlaceholder = isPlaceholder,
        modifier = Modifier
          .background(if (isYou) MenuBackground.track(dark = dark, theme = theme) else Color.Transparent)
          .tracksVisibility(if (isYou) ownPlaceIsVisible else null)
          .then(if (isYou && ownRow != null) Modifier.bringIntoViewRequester(ownRow) else Modifier)
          .testTag(if (isYou) A11y.Leaderboard.ownRow else A11y.Leaderboard.row(index + 1)),
      )
    }
  }
}

object LeaderboardList {
  /// The card's colour, a step off the menu's white or its dark page: the system's lightest grey.
  fun card(dark: Boolean): Color = SystemColors.systemGray6(dark)
}

/// One player's line: place, picture, name and flag, and rating.
@Composable
fun LeaderboardRow(rank: Int, entry: LeaderboardEntry, isYou: Boolean, modifier: Modifier = Modifier, isPlaceholder: Boolean = false) {
  val dark = isSystemInDarkTheme()
  Row(
    modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 16.dp).semantics(mergeDescendants = true) {},
    verticalAlignment = Alignment.CenterVertically,
  ) {
    ProfileText(
      "$rank", Font.subheadline, modifier = Modifier.width(30.dp).redacted(isPlaceholder),
      design = Font.Design.serif, weight = Font.Weight.semibold, color = SystemColors.secondaryLabel(dark),
      lineLimit = 1, monospacedDigit = true,
    )
    Spacer(Modifier.width(12.dp))

    PlayerAvatar(photo = entry.photo, width = 36.0)
    Spacer(Modifier.width(12.dp))

    Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
      ProfileText(
        Country.name(entry.name, withFlagOf = entry.country), Font.body,
        modifier = Modifier.weight(1f, fill = false).redacted(isPlaceholder),
        design = Font.Design.serif, weight = if (isYou) Font.Weight.semibold else Font.Weight.regular, lineLimit = 1,
      )
      if (isYou) YouTag(Modifier.padding(start = 8.dp))
    }
    // The stack's spacing either side of a spacer no narrower than 8.
    Spacer(Modifier.width(32.dp))

    ProfileText(
      "${entry.elo}", Font.body, modifier = Modifier.redacted(isPlaceholder),
      design = Font.Design.serif, weight = Font.Weight.semibold, lineLimit = 1, monospacedDigit = true,
    )
  }
}

/// A player's Play Games or Game Center photo, in a hexagon like the board's tiles; for a player
/// who has not moved to either, a small faint hexagon, as the board drew for a player with no flag
/// before photos came.
@Composable
fun PlayerAvatar(photo: PlayerPhoto?, width: Double, modifier: Modifier = Modifier) {
  val height = width * sqrt(3.0) / 2
  Box(modifier.size(width = width.dp, height = height.dp).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
    if (photo != null) {
      PlayerPhotoView(
        photo = photo,
        content = { image ->
          Image(platformImage = image, modifier = Modifier.matchParentSize().clip(FlatHexagon), contentScale = ContentScale.Crop)
        },
        placeholder = { Spacer(Modifier.matchParentSize()) },
      )
    } else {
      val faint = SystemColors.tertiaryLabel(isSystemInDarkTheme())
      Canvas(Modifier.size(width = (width * 0.47).dp, height = (width * 0.47 * sqrt(3.0) / 2).dp)) {
        drawOutline(FlatHexagon.createOutline(size, layoutDirection, this), color = faint, style = Stroke(width = 1.5.dp.toPx()))
      }
    }
  }
}

/// A player's photo, from the server's link to it (kept in the composition's `ImageCache`) or
/// from the JPEG itself, with `placeholder` until it is there.
@Composable
fun PlayerPhotoView(photo: PlayerPhoto, content: @Composable (PlatformImage) -> Unit, placeholder: @Composable () -> Unit) {
  when (photo) {
    is PlayerPhoto.url -> CachedAsyncImage(url = photo.url, content = content, placeholder = placeholder)
    is PlayerPhoto.jpeg -> {
      val image = remember(photo) {
        try {
          BitmapFactory.decodeByteArray(photo.data, 0, photo.data.size)
        } catch (_: Exception) {
          null
        }
      }
      if (image != null) content(image) else placeholder()
    }
  }
}

/// "You", beside the player's own name.
@Composable
fun YouTag(modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  // The darker accent the outlined buttons' words are in: white on the accent itself is too
  // faint at this size.
  Box(modifier.background(theme.words(dark = dark), Capsule).padding(horizontal = 7.dp, vertical = 2.dp)) {
    ProfileText(
      L("You"), Font.caption, design = Font.Design.serif, weight = Font.Weight.bold,
      color = if (dark) MenuBackground.color(dark = true) else Color.White, lineLimit = 1,
    )
  }
}

/// Words drawn as a grey bar while the board loads: the Swift's `redacted(reason: .placeholder)`.
fun Modifier.redacted(isRedacted: Boolean): Modifier = composed {
  if (!isRedacted) return@composed this
  val grey = SystemColors.label(isSystemInDarkTheme()).opacity(0.16)
  drawWithContent {
    val inset = size.height * 0.2f
    drawRoundRect(grey, topLeft = Offset(0f, inset), size = Size(size.width, size.height - 2 * inset), cornerRadius = CornerRadius(inset))
  }
}
