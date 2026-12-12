package com.owlorchard.hexchess

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/// A choice of one among a few, in the menu's own look: the options in the menu's serif on a pale
/// hexagon-ended track, the chosen one framed like an outlined menu button, sliding to the next
/// choice. Used in place of Material's segmented buttons, which are not the app's look (Sawyer,
/// December 2026), and whose type does not grow with `LocalMenuScale`.
///
/// The frame is one drawing, which is put under the chosen option: a new choice only moves it, and
/// the options keep their widths, so nothing else moves with it (`Segments`).
///
/// An option may have a look of its own when chosen (`look`), as the side's does: the frame
/// takes it as it slides, changing colour on the way. Such a picker, in black and white, sits on
/// a grey track (`greyTrack`), where the theme's tint clashed with it (Sawyer, December 2026).
///
/// The control is one group holding a radio button per option, the chosen one marked selected; an
/// identifier goes on the whole control (`modifier`).
///
///     MenuPicker(selection: $side, options: ["white", "black"]) { Text($0) }
///     MenuPicker(selection = side, onSelect = { side = it }, options = listOf("white", "black")) { L(it) }
@Composable
fun <Value> MenuPicker(
  selection: Value,
  onSelect: (Value) -> Unit,
  options: List<Value>,
  modifier: Modifier = Modifier,
  /// The chosen option's look, where it is not the menu's own (nil).
  look: (Value) -> MenuPickerLook? = { null },
  /// A neutral grey track in place of the pale accent, for a picker in black and white.
  greyTrack: Boolean = false,
  title: (Value) -> String,
) {
  val scale = LocalMenuScale.current
  val theme = LocalAppTheme.current
  val isDark = isSystemInDarkTheme()
  val chosen = options.indexOf(selection)
  val chosenLook = if (chosen >= 0) look(selection) else null
  // The pale accent, or a plain grey, a step off the page in light and dark mode alike.
  val track = if (greyTrack) (if (isDark) SystemColors.systemGray5(dark = true) else MenuPicker.lightGrey) else MenuBackground.track(dark = isDark, theme = theme)
  // The frame slides however the choice changes, and a look that follows another choice (the
  // CPU's level, the person's side) turns with that choice's frame, not at once.
  val pace = MenuPicker.pace
  val slid = remember { Animatable(chosen.coerceAtLeast(0).toFloat()) }
  LaunchedEffect(chosen) { if (chosen >= 0) slid.animateTo(chosen.toFloat(), pace.spec()) }
  val fill by animateColorAsState(chosenLook?.fill ?: MenuBackground.color(dark = isDark), pace.spec(), label = "frame fill")
  val outline by animateColorAsState(chosenLook?.outline ?: theme.accent, pace.spec(), label = "frame outline")
  /// Where each option is across the track, for the frame: its left edge and width, in pixels.
  val places = remember { Segments.Places() }

  Layout(
    content = {
      options.forEach { option ->
        val isChosen = option == selection
        val words by animateColorAsState(
          if (isChosen) look(option)?.words ?: theme.words(dark = isDark) else SystemColors.secondaryLabel(dark = isDark),
          pace.spec(), label = "option",
        )
        Box(
          modifier = Modifier
            .selectable(
              selected = isChosen, interactionSource = remember { MutableInteractionSource() }, indication = null,
              role = Role.RadioButton, onClick = { if (!isChosen) onSelect(option) },
            )
            .padding(horizontal = (MenuPicker.height * scale / 4).dp),
          contentAlignment = Alignment.Center,
        ) {
          // As wide as the option's name in the chosen one's heavier type, chosen or not, so
          // that choosing it does not widen it and push the others aside.
          MenuWords(title(option), size = MenuPicker.fontSize * scale, weight = FontWeight.SemiBold, modifier = Modifier.alpha(0f).clearAndSetSemantics { })
          MenuWords(
            title(option), size = MenuPicker.fontSize * scale, weight = if (isChosen) FontWeight.SemiBold else FontWeight.Medium,
            color = words,
          )
        }
      }
    },
    modifier = modifier
      .fillMaxWidth()
      .height((MenuPicker.height * scale).dp)
      .selectableGroup()
      .drawBehind {
        val shape = HexagonEdgeRectangleShape()
        drawOutline(shape.createOutline(size, layoutDirection, this), track)
        if (chosen < 0) return@drawBehind
        // Under the chosen option, framed like an outlined menu button, or in the option's own
        // look. Its edge is under the middle of the outline, or a hairline of a black fill shows
        // round a white outline.
        val frame = places.frame(at = slid.value) ?: return@drawBehind
        val inset = (MenuPicker.padding * scale).dp.toPx()
        val edge = (0.75 * scale).dp.toPx()
        translate(left = frame.first + edge, top = inset + edge) {
          val inner = shape.createOutline(Size(frame.second - 2 * edge, size.height - 2 * inset - 2 * edge), layoutDirection, this)
          drawOutline(inner, fill)
          drawOutline(inner, outline, style = Stroke(width = (1.5 * scale).dp.toPx()))
        }
      }
      .padding((MenuPicker.padding * scale).dp),
  ) { measurables, constraints ->
    val height = constraints.maxHeight
    val across = constraints.maxWidth
    val ideal = measurables.map { it.maxIntrinsicWidth(height).toDouble() }
    val widths = Segments.widths(ideal = ideal, across = across.toDouble())
    val placeables = measurables.mapIndexed { index, measurable ->
      val width = widths[index].roundToInt().coerceAtLeast(0)
      measurable.measure(Constraints.fixed(width, height))
    }
    layout(across, height) {
      val inset = (MenuPicker.padding * scale).dp.toPx()
      val lefts = ArrayList<Float>(placeables.size)
      var x = 0.0
      placeables.forEachIndexed { index, placeable ->
        lefts.add(if (layoutDirection == LayoutDirection.Rtl) (across - x - widths[index]).toFloat() + inset else x.toFloat() + inset)
        placeable.placeRelative(x.roundToInt(), 0)
        x += widths[index]
      }
      places.set(lefts = lefts, widths = widths.map { it.toFloat() })
    }
  }
}

/// The same, on a choice kept as state, the Swift's `$selection`:
/// `MenuPicker(selection = level, options = …) { … }` with `val level = remember { mutableStateOf(…) }`.
@Composable
fun <Value> MenuPicker(
  selection: MutableState<Value>,
  options: List<Value>,
  modifier: Modifier = Modifier,
  look: (Value) -> MenuPickerLook? = { null },
  greyTrack: Boolean = false,
  title: (Value) -> String,
) {
  MenuPicker(
    selection = selection.value, onSelect = { selection.value = it }, options = options, modifier = modifier,
    look = look, greyTrack = greyTrack, title = title,
  )
}

/// The picker's measures.
object MenuPicker {
  /// The track's height on a phone.
  const val height: Double = 44.0

  /// Between the track's edge and the options.
  internal const val padding: Double = 3.0

  /// The options' lettering.
  internal const val fontSize: Double = 17.0

  /// The grey track in light mode (`Color(white: 0.9)`); in dark mode it is the iPhone's
  /// `systemGray5`, a step off the page's black.
  internal val lightGrey = Color(0xFFE6E6E6)

  /// How the frame slides to a new choice.
  internal val pace: Animation get() = Animation.snappy(duration = 0.25)
}

/// How a `MenuPicker` draws its chosen option in place of the menu's own look: its fill and
/// outline, and the option's name.
data class MenuPickerLook(val fill: Color, val outline: Color, val words: Color) {
  companion object {
    /// A white piece: white, outlined and named in black, in light and dark mode alike.
    val whitePiece = MenuPickerLook(fill = Color.White, outline = Color.Black, words = Color.Black)

    /// A black piece: black, outlined and named in white.
    val blackPiece = MenuPickerLook(fill = Color.Black, outline = Color.White, words = Color.White)
  }
}

/// The options side by side across the track. They are all the same width where the longest name
/// fits in an equal share; where it does not (a long name among four options on a phone), each as
/// wide as its name and the rest of the track shared out equally, so no name is squeezed while a
/// short one has room to spare. Where even that does not fit, each is narrowed in proportion, and
/// its name shrinks.
internal object Segments {
  fun widths(ideal: List<Double>, across: Double): List<Double> {
    val count = ideal.size
    if (count == 0) return emptyList()
    val longest = ideal.max()
    val total = ideal.sum()
    return when {
      longest * count <= across -> List(count) { across / count }
      total <= across -> ideal.map { it + (across - total) / count }
      total > 0 -> ideal.map { it * across / total }
      else -> List(count) { across / count }
    }
  }

  /// Where the options were last placed, for the frame, which is drawn once they are.
  class Places {
    private var lefts: List<Float> = emptyList()
    private var widths: List<Float> = emptyList()

    fun set(lefts: List<Float>, widths: List<Float>) {
      this.lefts = lefts
      this.widths = widths
    }

    /// The frame's left edge and width while it is `at` between two options, as 1.4 is on its
    /// way from the second to the third.
    fun frame(at: Float): Pair<Float, Float>? {
      if (lefts.isEmpty()) return null
      val last = lefts.size - 1
      val from = floor(at).toInt().coerceIn(0, last)
      val to = ceil(at).toInt().coerceIn(0, last)
      val along = at - from
      return Pair(lefts[from] + (lefts[to] - lefts[from]) * along, widths[from] + (widths[to] - widths[from]) * along)
    }
  }
}
