package com.owlorchard.hexchess

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import kotlin.math.max

/// The Profile tab: the player's profile and achievements, a guest's as well as a signed-in
/// player's. The profile stays in place and the achievements scroll on their own: under it where
/// the space stands upright, no wider than reads well on a tablet; beside it where the space is
/// wide, and either side of the fold on a partly folded phone, in the same arrangements as the
/// Play tab's (`MenuArrangement`, `ProfileView`). The leaderboard opens from the main menu
/// (`MenuCornerButton`). No title in the top bar, as on the other tabs: the tab bar names it, and
/// the player's name heads the page. At its top left, where the Play tab has its trophy, a Play
/// Games player has Play Games (`ProfileCornerButton`).
@Composable
fun ProfileTab(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  val shape = LocalWindowShape.current
  val density = LocalDensity.current
  /// Where the page's space is in the window, in dp: what a folded half is measured against, as
  /// on the Play tab.
  var origin by remember { mutableStateOf(CGPoint.zero) }

  Column(modifier.fillMaxSize()) {
    if (account.isPlayGamesAccount) {
      HomeTopBar(leadingButtons = { ProfileCornerButton() })
    } else {
      HomeTopBar()
    }

    BoxWithConstraints(
      Modifier.weight(1f).fillMaxWidth().onGloballyPositioned { place ->
        val at = place.positionInWindow()
        val found = CGPoint(x = (at.x / density.density).toDouble(), y = (at.y / density.density).toDouble())
        if (found != origin) origin = found
      },
    ) {
      // The page fills the space from its corner, so a fold it is given lines up with the
      // window's.
      val size = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
      ProfileView(
        arrangement = MenuArrangement(size = size, fold = MenuFold.band(shape = shape, origin = origin, size = size)),
        size = size,
        beyond = Pair(max(origin.y, 0.0), max(shape.heightDp - origin.y - size.height, 0.0)),
      )
    }
  }
}

/// Play Games, at the Profile tab's top left, where the Play tab has its trophy and the Learn tab
/// its contents: opens the player's achievements in Play Games over the app. A game controller, a
/// symbol in the accent colour as the other tabs' buttons there are. Only for a Play Games player;
/// a guest's profile asks them to sign in.
@Composable
private fun ProfileCornerButton() {
  val playGames = LocalPlayGamesManager.current
  val label = "Play Games"
  IconButton(
    onClick = { playGames.showAchievements() },
    modifier = Modifier.testTag(A11y.Profile.gameCenter).semantics { contentDescription = label },
  ) {
    TopCornerIcon(tab = HomeTab.profile, systemName = "gamecontroller.fill")
  }
}
