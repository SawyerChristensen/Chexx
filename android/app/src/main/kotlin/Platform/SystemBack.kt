package com.owlorchard.hexchess

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.runtime.Composable

/// Android's system back — the edge swipe, or the button — which an iPhone hasn't got: while this is
/// composed and `enabled`, back calls `onBack` instead of leaving the app. With none enabled, back
/// leaves the app as usual.
///
///     SystemBack(enabled = isOpen) { close() }
///
/// The last one composed has it first, as Compose's `BackHandler`s do: one in a view that's up over
/// the screen (the ladder open, a card up close) is asked before the screen's own. A `@Preview`
/// has nothing to go back to, and nothing is registered there.
@Composable
fun SystemBack(enabled: Boolean = true, onBack: () -> Unit) {
  if (LocalOnBackPressedDispatcherOwner.current == null) return
  BackHandler(enabled = enabled, onBack = onBack)
}
