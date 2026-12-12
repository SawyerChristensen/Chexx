package com.owlorchard.hexchess

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/// Settings ▸ Theme: a swatch for each `AppTheme`, a tile split three ways in its board's three
/// shades, its name under it, the chosen one framed in its accent. Choosing one redraws the app at
/// once (`ChosenTheme`).
///
/// A button per theme, the chosen one marked selected.
///
/// `spacing`: between two swatches; the iPhone's 12, less where a card is narrow.
@Composable
fun ThemePicker(selection: AppTheme, onSelect: (AppTheme) -> Unit, modifier: Modifier = Modifier, spacing: Dp = 12.dp) {
  val dark = isSystemInDarkTheme()
  Row(modifier = modifier.testTag(A11y.Settings.themePicker), horizontalArrangement = Arrangement.spacedBy(spacing)) {
    for (theme in AppTheme.allCases) {
      val isChosen = theme == selection
      val name = theme.title
      // The frame fades in round the one chosen, and out round the one left.
      val frame by animateFloatAsState(if (isChosen) 1f else 0f, animationSpec = tween(200), label = "theme frame")
      Column(
        modifier = Modifier
          .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, role = Role.RadioButton) { onSelect(theme) }
          .semantics {
            contentDescription = name
            selected = isChosen
          }
          .testTag(A11y.Settings.theme(theme.rawValue)),
        verticalArrangement = Arrangement.spacedBy(3.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
      ) {
        // The swatch, 32 by 28, with 5 round it for the frame.
        Canvas(Modifier.size(width = 42.dp, height = 38.dp)) {
          val inset = 5.dp.toPx()
          for (third in 0 until 3) {
            val color = shade(of = third, theme = theme)
            val path = hexagonThird(third, inset)
            drawPath(path, color)
            // Covers the hairline that smoothing leaves between two parts.
            drawPath(path, color, style = Stroke(width = 0.5.dp.toPx()))
          }
          if (frame > 0f) drawPath(hexagon(inset = 0f), theme.accent, alpha = frame, style = Stroke(width = 2.dp.toPx()))
        }
        // The iPhone's caption2.
        Text(
          name,
          style = TextStyle(fontSize = 11.sp, lineHeight = 13.sp),
          fontWeight = if (isChosen) FontWeight.SemiBold else FontWeight.Normal,
          color = if (isChosen) SystemColors.label(dark) else SystemColors.secondaryLabel(dark),
          maxLines = 1,
          softWrap = false,
        )
      }
    }
  }
}

/// The same, on the choice kept as state: `ThemePicker(selection = rememberTheme())`.
@Composable
fun ThemePicker(selection: MutableState<AppTheme>, modifier: Modifier = Modifier, spacing: Dp = 12.dp) {
  ThemePicker(selection = selection.value, onSelect = { selection.value = it }, modifier = modifier, spacing = spacing)
}

/// `AppTheme.tiles` is the middle shade, the darkest, the lightest.
private fun shade(of: Int, theme: AppTheme): Color = when (of) {
  0 -> theme.tiles[1]
  1 -> theme.tiles[0]
  else -> theme.tiles[2]
}

/// A corner of the flat-topped hexagon that fits the canvas less `inset`, counted from the left,
/// counter-clockwise on screen.
private fun DrawScope.corner(index: Int, inset: Float): Offset {
  val width = size.width - 2 * inset
  val height = size.height - 2 * inset
  val radius = min(width / 2, height / sqrt(3f))
  val angle = index * Math.PI / 3
  return Offset(center.x - radius * cos(angle).toFloat(), center.y + radius * sin(angle).toFloat())
}

/// A third of the hexagon, from its middle to three of its corners: 0 the lower left, 1 the right,
/// 2 the top left, like a cube seen from a corner.
private fun DrawScope.hexagonThird(third: Int, inset: Float): Path = Path().apply {
  moveTo(center.x, center.y)
  for (index in 0..2) corner(2 * third + index, inset).let { lineTo(it.x, it.y) }
  close()
}

private fun DrawScope.hexagon(inset: Float): Path = Path().apply {
  for (index in 0 until 6) corner(index, inset).let { if (index == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) }
  close()
}

/// Each language names them in its own short words, so that a name fits under its swatch. (The
/// Swift's private `name`: a Kotlin enum's `name` is its case's.)
private val AppTheme.title: String
  get() = when (this) {
    AppTheme.beige -> L("Honey")
    AppTheme.green -> L("Fern")
    AppTheme.blue -> L("Navy")
  }
