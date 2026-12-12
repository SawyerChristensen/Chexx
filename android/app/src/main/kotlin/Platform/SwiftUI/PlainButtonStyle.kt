package com.owlorchard.hexchess

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics

/// SwiftUI's `Button { } label: { }.buttonStyle(.plain)`, on the label: the label as it's drawn,
/// taking the tap — and, while it can't (`.disabled(true)`), faded to half, as the plain style
/// fades a button that's off (measured off the iPhone's own drawing of one).
///
///     Button { buy() } label: { tile }                 tile(Modifier.plainButton(enabled = price != null) { buy() })
///         .buttonStyle(.plain)
///         .disabled(price == nil)
///
/// SwiftUI's `disabled` reaches every button inside what it's put on; here each is told.
fun Modifier.plainButton(enabled: Boolean = true, action: () -> Unit): Modifier = this
  .alpha(if (enabled) 1f else PlainButtonStyle.disabledOpacity)
  .semantics { role = Role.Button }
  .onTapGesture(enabled = enabled, action = action)

object PlainButtonStyle {
  /// How much of a plain button shows while it's disabled.
  const val disabledOpacity = 0.5f
}
