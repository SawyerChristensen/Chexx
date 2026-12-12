package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/// Shown while the matchmaking queue looks for an opponent.
///
// ANDROID: what a `ModalBottomSheet` holds (`OnlineMenu` puts it in one, half the window tall as
// the iPhone's sheet is): the spinner, the words, and Cancel on the menu's own shape.
@Composable
fun RandomMatchSheet(onCancel: () -> Unit, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  Column(
    modifier.fillMaxWidth().padding(16.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
  ) {
    ProgressView(Modifier.padding(16.dp))

    Searching(Modifier.padding(16.dp))

    Box(
      Modifier
        .padding(16.dp)
        .clip(HexagonEdgeRectangleShape())
        .background(theme.accent)
        .clickable(role = Role.Button, onClick = onCancel)
        .widthIn(min = 200.dp)
        .height(60.dp)
        .padding(horizontal = 16.dp),
      contentAlignment = Alignment.Center,
    ) {
      ProfileText(
        L("Cancel"), Font.system(26.0, Font.Weight.semibold, Font.Design.serif),
        color = if (dark) SystemColors.systemGray6(dark = true) else Color.White, lineLimit = 1,
      )
    }
  }
}

object RandomMatchSheet {
  /// What the sheet stands on: the system's own sheet colour, a step off the page in the dark.
  fun color(dark: Boolean): Color = if (dark) SystemColors.secondarySystemBackground(dark = true) else Color.White
}

/// "Searching for opponent", then one, two and three dots, over and over.
@Composable
private fun Searching(modifier: Modifier = Modifier) {
  var dots by remember { mutableIntStateOf(0) }
  LaunchedEffect(Unit) {
    while (true) {
      delay(500)
      dots = (dots + 1) % 4
    }
  }
  // Random matchmaking searching text.
  ProfileText(
    L("Searching for opponent") + ".".repeat(dots), Font.system(22.0, Font.Weight.semibold, Font.Design.serif),
    modifier = modifier.heightIn(min = 26.dp), color = if (dark()) Color.White else Color.Black, alignment = TextAlign.Center,
  )
}

@Composable
private fun dark(): Boolean = isSystemInDarkTheme()
