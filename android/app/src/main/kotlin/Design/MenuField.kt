package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/// A text field in the menu's look: the menu's serif on the pale hexagon-ended track that the
/// pickers sit on, a little taller than a picker, times `LocalMenuScale`. The Swift's
/// `TextField(…).menuField()`.
///
///     MenuField(value = code, onValueChange = { code = it }, placeholder = L("Game Code"), keyboardOptions = codeEntryKeyboard)
@Composable
fun MenuField(
  value: String,
  onValueChange: (String) -> Unit,
  modifier: Modifier = Modifier,
  placeholder: String = "",
  enabled: Boolean = true,
  textAlign: TextAlign = TextAlign.Start,
  keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
  keyboardActions: KeyboardActions = KeyboardActions.Default,
  leadingIcon: (@Composable () -> Unit)? = null,
  trailingIcon: (@Composable () -> Unit)? = null,
) {
  val scale = LocalMenuScale.current
  val theme = LocalAppTheme.current
  val isDark = isSystemInDarkTheme()
  val track = MenuBackground.track(dark = isDark, theme = theme)
  val style = TextStyle(
    color = SystemColors.label(dark = isDark), fontSize = with(LocalDensity.current) { (MenuField.fontSize * scale).dp.toSp() },
    fontFamily = FontFamily.Serif, textAlign = textAlign,
  )
  BasicTextField(
    value = value,
    onValueChange = onValueChange,
    modifier = modifier
      .fillMaxWidth()
      .height((MenuField.height * scale).dp)
      .drawBehind { drawOutline(HexagonEdgeRectangleShape().createOutline(size, layoutDirection, this), track) }
      // Clear of the pointed ends, as on the buttons.
      .padding(horizontal = (MenuField.height * scale / 3).dp),
    enabled = enabled,
    textStyle = style,
    singleLine = true,
    keyboardOptions = keyboardOptions,
    keyboardActions = keyboardActions,
    cursorBrush = SolidColor(theme.words(dark = isDark)),
    decorationBox = { field ->
      Row(verticalAlignment = Alignment.CenterVertically) {
        leadingIcon?.invoke()
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
          if (value.isEmpty() && placeholder.isNotEmpty()) {
            androidx.compose.foundation.text.BasicText(
              placeholder, modifier = Modifier.fillMaxWidth(), maxLines = 1,
              style = style.copy(color = SystemColors.tertiaryLabel(dark = isDark)),
            )
          }
          field()
        }
        trailingIcon?.invoke()
      }
    },
  )
}

/// The field's measures on a phone.
object MenuField {
  const val height: Double = 54.0
  internal const val fontSize: Double = 19.0
}
