package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/// The player's page, the Profile tab: their profile and achievements, a guest's too, with what
/// signing in to Play Games brings.
///
/// Two parts, on every screen: the profile, the player's picture, name, rating and flag (a guest's
/// figure and the card that asks them to sign in); and the achievements, their heading and bar
/// over the list, then the account's buttons. Only the list and what follows it scroll, under the
/// bar: however far down it goes, the profile and the heading stay where they are. The page is
/// arranged as the Play tab is (`MenuArrangement`): where the space stands upright the profile is
/// over the achievements; where it is wide (a tablet on its side) the two are side by side, either
/// side of the middle; and on a partly folded phone either side of the fold. Parted, the profile
/// is in the half before, the left or (held like a laptop) the top, at the half's optical middle
/// as the Play tab's logo is (`OpticalMiddle`), and the achievements in the half after it. There
/// the profile's half scrolls too, should it not fit.
///
/// - Parameter arrangement: over, beside or either side of a fold, for the page's space and where
///   its screen folds.
/// - Parameter size: the page's space, which it fills from its top leading corner.
/// - Parameter beyond: how far the screen goes on above and below the space: the bars, and the
///   status bar where it is on top.
@Composable
fun ProfileView(arrangement: MenuArrangement, size: CGSize, beyond: Pair<Double, Double>, modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  val playGames = LocalPlayGamesManager.current
  var playGamesImage by remember { mutableStateOf<PlatformImage?>(null) }

  LaunchedEffect(account.playGamesPlayer) {
    // Shown here only: the server has it from `AppComposition`, which puts it up at launch.
    playGames.loadPlayGamesProfileImage { playGamesImage = it }
  }

  PlayGamesSignInHelp()

  /// The top of the profile, a guest's or a signed-in player's: what stays in place.
  val profile: @Composable () -> Unit = {
    if (account.isLoggedIn) ProfileDetails(playGamesImage = playGamesImage) else GuestProfile()
  }

  // Where the page parts in two, if it does: the band to keep clear between the halves, in the
  // page's space, and whether it runs down the page. Wide, a narrow band down the middle; folded,
  // the fold's band. Nil where the space stands upright.
  val band: CGRect?
  val isVertical: Boolean
  when (arrangement) {
    MenuArrangement.stacked -> {
      band = null
      isVertical = false
    }
    MenuArrangement.sideBySide -> {
      band = CGRect(x = (size.width - ProfileLayout.middleGap) / 2, y = 0.0, width = ProfileLayout.middleGap, height = size.height)
      isVertical = true
    }
    is MenuArrangement.folded -> {
      band = arrangement.fold.band
      isVertical = arrangement.fold.isVertical
    }
  }

  // The profile before the parting's band and the achievements after it, the band clear between
  // them; upright, with no parting, the profile over the achievements, as tall as it is.
  when {
    band == null -> Column(modifier.fillMaxSize()) {
      // Upright, as tall as the profile, which has no need to scroll.
      ProfileColumn(Modifier.padding(top = 16.dp, bottom = 4.dp)) { profile() }
      Achievements(Modifier.weight(1f).fillMaxWidth().padding(top = 8.dp)) // upright, 12 in all from the profile
    }
    // Side by side, or held like a book, the profile's half runs from the top of the screen to
    // the bottom.
    isVertical -> Row(modifier.fillMaxSize()) {
      Box(Modifier.width(max(band.minX, 0.0).dp).fillMaxHeight().verticalScroll(rememberScrollState())) {
        OpticalMiddle(height = size.height, above = beyond.first, below = beyond.second) {
          ProfileColumn(Modifier.padding(vertical = 16.dp)) { profile() }
        }
      }
      Spacer(Modifier.width(band.width.dp))
      Achievements(Modifier.weight(1f).fillMaxHeight().padding(top = 16.dp))
    }
    // Held like a laptop, from the top to the fold.
    else -> Column(modifier.fillMaxSize()) {
      Box(Modifier.height(max(band.minY, 0.0).dp).fillMaxWidth().verticalScroll(rememberScrollState())) {
        OpticalMiddle(height = band.minY, above = beyond.first, below = 0.0) {
          ProfileColumn(Modifier.padding(vertical = 16.dp)) { profile() }
        }
      }
      Spacer(Modifier.height(band.height.dp))
      Achievements(Modifier.weight(1f).fillMaxWidth().padding(top = 16.dp))
    }
  }
}

private object ProfileLayout {
  /// From the achievements' bar to where the list is cut off as it scrolls under it.
  const val underBar = 4.0
  /// From there to the top of the list, while it is not scrolled.
  const val listInset = 12.0
  /// Side by side, the room between the halves, besides the columns' own margins.
  const val middleGap = 16.0
}

/// The achievements' heading and bar, which stay; under them the achievements, then the account's
/// buttons, which scroll.
@Composable
private fun Achievements(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  Column(modifier) {
    ProfileColumn(Modifier.padding(bottom = ProfileLayout.underBar.dp)) { AchievementHeading() }
    Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
      ProfileColumn(Modifier.padding(top = ProfileLayout.listInset.dp, bottom = 16.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(achievementButtonSpacing)) {
          AchievementList()
          if (account.isLoggedIn) ProfileAccountButtons()
        }
      }
    }
  }
}

/// A column of the page: no wider than reads well, in the middle of the width it is given.
@Composable
private fun ProfileColumn(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  Box(modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
    Box(Modifier.widthIn(max = 600.dp).fillMaxWidth().padding(horizontal = 16.dp)) { content() }
  }
}

/// The profile in its half of a wide or partly folded screen, at the half's optical middle, placed
/// much as the Play tab places its logo in its half (`MenuLayout`): 45% of the spare height above
/// it and 55% below, with the half running on to the screen's edge where it runs to a bar, though
/// nothing goes under the bar; but at least a third of the spare height either side, so as not to
/// be pressed against a bar. From the top, for the half to scroll, where the profile does not fit.
/// Side by side and held like a book too, where the logo is at half: Sawyer chose 45% for the
/// profile there.
///
/// - Parameter height: the half's height, under the bars.
/// - Parameter above: how far the screen goes on above the half: the bars, where the half runs to
///   them; none at the fold.
/// - Parameter below: the same, below it.
@Composable
private fun OpticalMiddle(height: Double, above: Double, below: Double, content: @Composable () -> Unit) {
  /// How much of the spare height goes above the profile, the rest below.
  val spareAbove = 0.45
  Layout(content = content) { measurables, constraints ->
    val width = constraints.maxWidth
    val profile = measurables.first().measure(Constraints(minWidth = width, maxWidth = width))
    val half = max(height.dp.roundToPx(), profile.height)
    val spare = max(half - profile.height, 0).toDouble()
    val middle = ((above + below).dp.toPx() + half - profile.height) * spareAbove - above.dp.toPx()
    val gap = min(max(middle, spare / 3), spare * 2 / 3)
    layout(width, half) { profile.place(0, gap.roundToInt()) }
  }
}
