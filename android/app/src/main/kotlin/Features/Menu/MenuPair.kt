package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.roundToInt

/// A Play page's buttons in the main menu's arrangement: the featured button, then pairs under it,
/// the same gap apart on every page so the buttons turn into one another in place (`MenuMorph`).
@Composable
fun MenuButtonStack(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
  val scale = LocalMenuScale.current
  Column(
    modifier = modifier.fillMaxWidth(),
    verticalArrangement = Arrangement.spacedBy((MenuButtonStack.rowGap * scale).dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    content = content,
  )
}

object MenuButtonStack {
  /// Between the featured button and the pair under it, and between pairs.
  const val rowGap: Double = 30.0
}

/// Two buttons side by side, each half the width, as Pass & Play and Online are on the main menu.
/// One alone, as Resume is on a page without a Back of its own, keeps that width, in the middle.
/// A row a page empties for a while, as Join's does looking nearby, keeps its height, so nothing
/// else moves; a page with nothing at all for a row leaves it out.
@Composable
fun MenuPair(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  val scale = LocalMenuScale.current
  Layout(content = content, modifier = modifier.fillMaxWidth()) { measurables, constraints ->
    val spacing = (12 * scale).dp.roundToPx()
    val least = (MenuButtonLabel.height * scale).dp.roundToPx()
    val width = if (constraints.hasBoundedWidth) constraints.maxWidth else (MenuButtonLabel.width * scale).dp.roundToPx()
    val half = max(0, (width - spacing) / 2)
    val placeables = measurables.take(2).map { it.measure(Constraints(minWidth = half, maxWidth = half, maxHeight = constraints.maxHeight)) }
    val height = max(least, placeables.maxOfOrNull { it.height } ?: 0).coerceAtMost(constraints.maxHeight)
    layout(width, height) {
      if (placeables.size == 1) {
        placeables[0].placeRelative(((width - half) / 2.0).roundToInt(), (height - placeables[0].height) / 2)
      } else {
        placeables.forEachIndexed { index, placeable ->
          placeable.placeRelative(index * (half + spacing), (height - placeable.height) / 2)
        }
      }
    }
  }
}

/// Back, at the left of the pair under a page's featured button, where the main menu has Pass &
/// Play. On the Online page, where Host has that place, it stands in a row of its own and turns
/// into nothing (`slot` nil). Only where the top bar's arrow is not at the top left
/// (`LocalMenuHasPageBack`), which on Android is nowhere yet: this is nothing, and the arrow and
/// the system's back gesture are the way back (`MenuCornerButton`, `PlayTab`).
@Composable
fun MenuBackButton(slot: MenuSlot? = MenuSlot.leading, modifier: Modifier = Modifier, action: () -> Unit) {
  if (!LocalMenuHasPageBack.current) return
  MenuButton(action = action, modifier = modifier.testTag(A11y.Menu.pageBack).morphs(`as` = slot)) {
    MenuButtonLabel(L("Back"), systemImage = "chevron.backward", size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined)
  }
}

/// The Play tab's submenus have a Back of their own (`MenuBackButton`): the Swift's
/// `menuHasPageBack`, which `PlayTab` sets on an iPhone Duo. False on Android.
val LocalMenuHasPageBack = compositionLocalOf { false }
