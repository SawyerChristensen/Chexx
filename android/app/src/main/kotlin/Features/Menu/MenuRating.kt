package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/// The player's rating, "Elo: 1500", in the middle of the Play tab's top row (`HomeTopBar`'s
/// `middle`), on the main menu and its Online pages. Not for a guest, who has no rating. On the
/// other pages it fades as the page turns, as whatever has no counterpart does
/// (`fadesAsPageLeaves()`). Elo is a name (Arpad Elo's), not an acronym. It is the theme's accent,
/// as the trophy and the gear either side of it are (Sawyer, December 2026), not the accent's
/// darker words. A tap on it opens the leaderboard, as the trophy does: an extra, not a button
/// (Sawyer, December 2026), so nothing marks it as one or says so,
/// not to TalkBack either: the trophy is there for that.
@Composable
fun MenuRating(isShown: Boolean, showLeaderboard: () -> Unit, modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  val theme = LocalAppTheme.current
  if (!account.isLoggedIn) return
  val opacity = remember { Animatable(if (isShown) 1f else 0f) }
  LaunchedEffect(isShown) {
    // Gone early in a page's turn and back late in it (`menuFadeOut`, `menuFadeIn`).
    val pace = if (isShown) MenuRating.fadeIn else MenuRating.fadeOut
    delay((pace.delay * 1000).toLong())
    opacity.animateTo(if (isShown) 1f else 0f, pace.spec())
  }
  val show by rememberUpdatedState(showLeaderboard)
  // The number verbatim, as the leaderboard and the profile write it.
  MenuWords(
    L("Elo: %@", "${account.elo}"), size = MenuRating.fontSize, weight = FontWeight.SemiBold, color = theme.accent,
    modifier = modifier.graphicsLayer { alpha = opacity.value }
      .then(if (isShown) Modifier else Modifier.clearAndSetSemantics { })
      .then(if (isShown) Modifier.pointerInput(Unit) { detectTapGestures { show() } } else Modifier)
      .testTag(A11y.Menu.rating)
      // As tall to press as a button is.
      .padding(vertical = 9.dp),
  )
}

object MenuRating {
  /// The main menu and the Online pages (Online, Host and Join); not Single Player's or Pass &
  /// Play's.
  fun isShown(on: PlayTab.Page): Boolean = when (on) {
    PlayTab.Page.main, PlayTab.Page.online, PlayTab.Page.host, PlayTab.Page.join -> true
    PlayTab.Page.singlePlayer, PlayTab.Page.passAndPlay -> false
  }

  internal const val fontSize: Double = 21.0

  /// What has no counterpart on the next page goes early in the turn...
  internal val fadeOut: Animation get() = Animation.easeOut(duration = 0.1)

  /// ...and comes in late in it.
  internal val fadeIn: Animation get() = Animation.easeOut(duration = 0.16).delay(0.08)
}
