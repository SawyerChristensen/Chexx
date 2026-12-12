package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag

/// The Pass & Play submenu's buttons: a new game, and under it the game in progress, if there is
/// one, with the page's Back where it has one (`MenuBackButton`).
///
/// Shown only when there is something to choose: with one variant and no game to resume, the
/// main menu's Pass & Play button starts a game at once.
@Composable
fun PassAndPlayMenu(
  hasSavedGame: Boolean,
  /// Back to the main menu.
  back: () -> Unit,
  /// Shows a game in the menu's place (`PlayTab`).
  play: (GameSetup) -> Unit,
  modifier: Modifier = Modifier,
) {
  val hasPageBack = LocalMenuHasPageBack.current
  MenuButtonStack(modifier = modifier) {
    MenuButton(
      action = { play(GameSetup.passAndPlay(resume = false)) },
      modifier = Modifier.testTag(A11y.Menu.newGame).morphs(`as` = MenuSlot.featured),
    ) {
      MenuButtonLabel(L("New Game"))
    }

    if (hasPageBack || hasSavedGame) {
      MenuPair {
        MenuBackButton(action = back)
        if (hasSavedGame) ResumeButton(setup = GameSetup.passAndPlay(resume = true), play = play)
      }
    }
  }
}

object PassAndPlayMenu {
  /// Whether the main menu opens this, rather than starting a game.
  fun offersAChoice(hasSavedGame: Boolean): Boolean =
    hasSavedGame // || Variant.all.size > 1, once variants can be switched (`VariantPicker`)
}
