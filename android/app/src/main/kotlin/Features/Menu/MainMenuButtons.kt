package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag

/// The main menu's buttons, before a submenu is open: Single Player, and Pass & Play and Online
/// side by side under it.
// ANDROID: no SharePlay row (there is no FaceTime), and no Leaderboard button of the menu's own,
// which is the Mac's: the trophy at the top left opens it (`MenuCornerButton`).
@Composable
fun MainMenuButtons(
  /// Pass & Play opens its submenu when there is a game to resume or a variant to choose;
  /// otherwise it starts a game.
  hasSavedPassAndPlayGame: Boolean,
  open: (PlayTab.Page) -> Unit,
  /// Shows a game in the menu's place (`PlayTab`).
  play: (GameSetup) -> Unit,
  modifier: Modifier = Modifier,
) {
  MenuButtonStack(modifier = modifier) {
    // The submenu holds the side picker, so it opens even without a saved game.
    MenuButton(
      action = { open(PlayTab.Page.singlePlayer) },
      modifier = Modifier.testTag(A11y.Menu.singlePlayer).morphs(`as` = MenuSlot.featured),
    ) {
      MenuButtonLabel(L("Single Player"))
    }

    MenuPair {
      MenuButton(
        action = {
          if (PassAndPlayMenu.offersAChoice(hasSavedGame = hasSavedPassAndPlayGame)) {
            open(PlayTab.Page.passAndPlay)
          } else {
            play(GameSetup.passAndPlay(resume = true))
          }
        },
        modifier = Modifier.testTag(A11y.Menu.passAndPlay).morphs(`as` = MenuSlot.leading),
      ) {
        MenuButtonLabel(L("Pass & Play"), size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined)
      }

      MenuButton(
        action = { open(PlayTab.Page.online) },
        modifier = Modifier.testTag(A11y.Menu.online).morphs(`as` = MenuSlot.trailing),
      ) {
        MenuButtonLabel(L("Online"), size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined)
      }
    }
  }
}
