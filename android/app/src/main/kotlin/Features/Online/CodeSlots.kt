package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.dp

/// The code being typed on Join's page, on the featured button in place of Enter Code, a letter to
/// a slot, as Pocket Poker shows a table's, with the slots still to be typed left as dashes. The
/// code Host made is shown in the page's title instead (`MenuTitle`).
///
/// In the colour of the button it stands on (`LocalContentColor`).
@Composable
fun CodeSlots(code: String, modifier: Modifier = Modifier) {
  val scale = LocalMenuScale.current
  val letters = code.take(CodeSlots.length)
  Row(modifier, horizontalArrangement = Arrangement.spacedBy((6 * scale).dp), verticalAlignment = Alignment.CenterVertically) {
    for (index in 0 until CodeSlots.length) {
      val isTyped = index < letters.length
      // The menu's serif, each letter in a slot of its own width, so the code is as even as a
      // monospaced one.
      MenuWords(
        if (isTyped) letters[index].toString() else "–", size = 30 * scale,
        modifier = Modifier.width((28 * scale).dp).alpha(if (isTyped) 1f else 0.4f),
      )
    }
  }
}

/// What the Swift keeps on the view's type: `CodeSlots.length`, `CodeSlots.cleaned(_:)`.
object CodeSlots {
  /// Six capital letters, as 1.x and the server make them.
  const val length = 6

  /// What can be part of a code, typed in any case: its letters, made capitals, and no more of
  /// them than a code has. Anything else, a slash included (it would name another document on the
  /// server), is left out.
  fun cleaned(text: String): String = text.uppercase().filter { it in 'A'..'Z' }.take(length)
}
