package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/// One choice in a submenu: a small caption over its control, as wide as the menu's buttons. The
/// caption is the menu's serif, in the iPhone's secondary grey.
@Composable
fun MenuOption(title: String, modifier: Modifier = Modifier, control: @Composable () -> Unit) {
  val scale = LocalMenuScale.current
  Column(
    modifier = modifier.fillMaxWidth(),
    verticalArrangement = Arrangement.spacedBy((6 * scale).dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    MenuWords(title, size = 18 * scale, weight = FontWeight.Medium, color = SystemColors.secondaryLabel(dark = isSystemInDarkTheme()))
    control()
  }
}
