package com.owlorchard.hexchess

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription

/// The Play tab's button at the top left: on the main menu the leaderboard's trophy; on a submenu
/// the way back. The player's rating is the top row's middle (`MenuRating`).
///
/// One button that changes, not two that take turns: opening a submenu, the trophy turns into the
/// back arrow where it stands, and the settings button beside it stays as it is. `PlayTab`
/// presents the leaderboard.
///
/// It is a submenu's way back, one page back, as the system's back gesture is. In a game, which
/// the Play tab shows in the menu's place, it is the way out of the game, back to the page it was
/// started from (`leavesGame`).
@Composable
fun MenuCornerButton(
  /// The button leads back, rather than to the leaderboard.
  isBack: Boolean,
  /// The page has no Back of its own: this one goes one page back.
  isOnlyBack: Boolean,
  /// The button leaves a game.
  leavesGame: Boolean = false,
  modifier: Modifier = Modifier,
  action: () -> Unit,
) {
  val account = LocalAccount.current
  val label = if (leavesGame) L("Back") else if (!isBack) L("Leaderboard") else if (isOnlyBack) L("Back") else L("Main Menu")
  val identifier = if (leavesGame) A11y.Game.back else if (isBack) A11y.Menu.back else A11y.Menu.leaderboard
  val rating = if (!isBack && !leavesGame && account.isLoggedIn) "${account.elo}" else ""
  IconButton(
    onClick = action,
    modifier = modifier.testTag(identifier).semantics {
      contentDescription = label
      if (rating.isNotEmpty()) stateDescription = rating
    },
  ) {
    Crossfade(
      targetState = if (isBack || leavesGame) MenuCornerButton.backSymbol else MenuCornerButton.leaderboardSymbol,
      animationSpec = tween(200), label = "corner",
    ) { symbol ->
      TopCornerIcon(tab = HomeTab.play, systemName = symbol)
    }
  }
}

object MenuCornerButton {
  /// The way back's icon.
  const val backSymbol = "chevron.backward"

  /// The leaderboard's (`LeaderboardView.symbol`).
  const val leaderboardSymbol = "trophy.fill"
}
