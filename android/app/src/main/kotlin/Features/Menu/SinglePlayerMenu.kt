package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp

/// The single-player submenu's options: the variant, the side and the level. Over the page's
/// buttons (`SinglePlayerMenu`).
@Composable
fun SinglePlayerOptions(modifier: Modifier = Modifier) {
  /// The side the person takes against the CPU.
  var side by rememberSetting(SettingsKey.singlePlayerHumanColor, default = "white")
  val scale = LocalMenuScale.current
  Column(
    // The pickers have no counterparts on the main menu: they fade as the page comes and goes.
    modifier = modifier.fillMaxWidth().fadesAsPageLeaves(),
    verticalArrangement = Arrangement.spacedBy((18 * scale).dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    VariantPicker()

    MenuOption(L("Play as")) {
      // Chosen, a side looks like its pieces: white outlined in black, or black in white.
      MenuPicker(
        selection = side, onSelect = { side = it }, options = listOf("white", "black"),
        modifier = Modifier.testTag(A11y.Menu.playAsPicker),
        look = { if (it == "white") MenuPickerLook.whitePiece else MenuPickerLook.blackPiece },
        greyTrack = true,
      ) { option -> if (option == "white") L("white") else L("black") }
    }

    CPULevelPicker(personSide = side)
  }
}

/// The single-player submenu's buttons, under the options (`SinglePlayerOptions`): a new game,
/// and under it the game in progress, if there is one, with the page's Back where it has one
/// (`MenuBackButton`).
@Composable
fun SinglePlayerMenu(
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
      action = { play(GameSetup.cpu(resume = false)) },
      modifier = Modifier.testTag(A11y.Menu.newGame).morphs(`as` = MenuSlot.featured),
    ) {
      MenuButtonLabel(L("New Game"))
    }

    if (hasPageBack || hasSavedGame) {
      MenuPair {
        MenuBackButton(action = back)
        if (hasSavedGame) ResumeButton(setup = GameSetup.cpu(resume = true), play = play)
      }
    }
  }
}

/// Resume, in the row under New Game: at the right beside the page's Back, where the main menu has
/// Online, or alone in the middle.
@Composable
fun ResumeButton(
  setup: GameSetup,
  /// Shows a game in the menu's place (`PlayTab`).
  play: (GameSetup) -> Unit,
  modifier: Modifier = Modifier,
) {
  MenuButton(action = { play(setup) }, modifier = modifier.testTag(A11y.Menu.resumeGame).morphs(`as` = MenuSlot.trailing)) {
    MenuButtonLabel(L("Resume"), size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined)
  }
}
