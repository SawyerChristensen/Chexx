package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.unit.dp
import androidx.compose.material3.Text as MaterialText

/// One of an alert's buttons: SwiftUI's `Button("Try Again") { … }` inside `alert`'s actions, and
/// `Button("OK", role: .cancel) {}` for the one that only puts it away.
class AlertButton(val title: String, val isCancel: Boolean = false, val action: () -> Unit = {})

/// SwiftUI's `alert(_:isPresented:presenting:actions:message:)`: the system's own dialog, up for as
/// long as this is composed.
///
///     .alert(Text(problem?.title ?? ""), isPresented: …, presenting: problem) { problem in
///         Button("Try Again") { … }
///         Button("OK", role: .cancel) {}
///     } message: { problem in Text(problem.message) }
///
///     problem?.let {
///       Alert(title = it.title, message = it.message,
///             buttons = listOf(AlertButton(L("Try Again")) { … }, AlertButton(L("OK"), isCancel = true)),
///             onDismiss = { problem = null })
///     }
///
/// `onDismiss` is the binding going false: called once the dialog has gone, whichever way it went —
/// a button, a tap outside it, Back. A button's own `action` runs before it.
///
/// ANDROID: Material's alert dialog, in the app's theme: the cancel button at the start of its
/// row of text buttons, the others after it, as Material lays a dismiss and a confirm.
@Composable
fun Alert(title: String, message: String?, buttons: List<AlertButton>, onDismiss: () -> Unit) {
  // A preview has no window to put a dialog in.
  if (LocalInspectionMode.current) return
  val others = buttons.filter { !it.isCancel }
  val cancel = buttons.firstOrNull { it.isCancel }
  @Composable
  fun Button(button: AlertButton) {
    TextButton(onClick = {
      button.action()
      onDismiss()
    }) { MaterialText(button.title) }
  }
  AlertDialog(
    onDismissRequest = onDismiss,
    confirmButton = {
      Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (button in others) Button(button) }
    },
    dismissButton = cancel?.let { { Button(it) } },
    title = { MaterialText(title) },
    text = message?.takeIf { it.isNotEmpty() }?.let { { MaterialText(it) } },
  )
}
