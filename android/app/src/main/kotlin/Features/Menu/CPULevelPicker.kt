package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag

/// How hard the CPU plays, under the side picker in the single-player menu. Remembered between
/// games; Medium until chosen. The chosen level looks like the CPU's pieces, the other side to
/// the person's: black while they play white, white while they play black (Sawyer, December
/// 2026).
@Composable
fun CPULevelPicker(
  /// The side the person takes, `"white"` or `"black"` (`SettingsKey.singlePlayerHumanColor`).
  personSide: String,
  modifier: Modifier = Modifier,
) {
  var level by rememberSetting(SettingsKey.cpuLevel, default = CPULevel.medium.id)
  MenuOption(L("CPU Level"), modifier = modifier) {
    MenuPicker(
      selection = level, onSelect = { level = it }, options = CPULevel.all.map { it.id },
      modifier = Modifier.testTag(A11y.Menu.levelPicker),
      look = { if (personSide == "black") MenuPickerLook.whitePiece else MenuPickerLook.blackPiece },
      greyTrack = true,
    ) { id -> CPULevelPicker.name(of = CPULevel.all.firstOrNull { it.id == id } ?: CPULevel.medium) }
  }
}

object CPULevelPicker {
  fun name(of: CPULevel): String = when (of) {
    CPULevel.easy -> L("Easy")
    CPULevel.hard -> L("Hard")
    CPULevel.extraHard -> L("Brutal")
    else -> L("Medium")
  }
}
