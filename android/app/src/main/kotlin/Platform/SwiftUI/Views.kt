package com.owlorchard.hexchess

import android.graphics.RenderEffect
import android.os.Build
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em

// The SwiftUI the views lean on that Compose has no one-word answer for. See android/PORTING.md.

/// `@Environment(\.designScale)`: how much bigger than the phone design the screen is drawn
/// (`HomeLayout`). 1 on a screen the size of the phone the app was designed on.
val LocalDesignScale = compositionLocalOf { 1.0 }

/// The safe area's insets, in points: what `GeometryProxy.safeAreaInsets` gives at the root.
val LocalSafeAreaInsets = compositionLocalOf { EdgeInsets() }

/// `@Environment(\.accessibilityReduceMotion)`: Android's "Remove animations".
val LocalReduceMotion = staticCompositionLocalOf { false }

/// How much bigger than their usual size the named text styles are drawn: the Swift's
/// `dynamicTypeSize(size.scaled(by: layout.scale))` at the home screen's root, which on a bigger
/// screen steps every `.caption` and `.headline` up with the layout. 1 on the phone.
val LocalDynamicTypeScale = compositionLocalOf { 1.0 }

/// The step iOS's text sizes take for a layout drawn `scale` times the phone's: body text is 17
/// points by default, and the setting chosen is the one whose body text is nearest 17 × `scale`
/// as a proportion (`DynamicTypeSize.scaled(by:)`, Tokens.swift). What comes back is that
/// setting's body size over 17, for `LocalDynamicTypeScale`.
fun dynamicTypeScale(scale: Double): Double {
  if (scale == 1.0 || scale <= 0) return 1.0
  val bodySizes = listOf(14.0, 15.0, 16.0, 17.0, 19.0, 21.0, 23.0, 28.0, 33.0, 40.0, 47.0, 53.0)
  val wanted = 17.0 * scale
  return bodySizes.minBy { kotlin.math.abs(kotlin.math.ln(it / wanted)) } / 17.0
}

/// What words are drawn in where nothing says otherwise: `foregroundStyle` on a container.
val LocalForegroundColor = compositionLocalOf { Color.White }

/// The font words are drawn in where nothing says otherwise: `font` on a container.
val LocalFont = compositionLocalOf { Font.body }

/// SwiftUI's `Text`, already in the player's language: pass `L("…")` for a literal, the string
/// itself for anything that isn't the app's own words.
///
///     Text("Quick Play").font(.headline).foregroundStyle(.white)
///     Text(L("Quick Play"), font = Font.headline, color = Color.white)
///
/// Sizes are points, as the Swift has them — the same on every phone, whatever its text size is
/// set to, as the layouts they're in are drawn to scale. `minimumScaleFactor` shrinks a line that
/// doesn't fit, as it does on iOS; `lineLimit` is the most lines it runs to.
@Composable
fun Text(
  text: String,
  modifier: Modifier = Modifier,
  font: Font = LocalFont.current,
  color: Color = LocalForegroundColor.current,
  alignment: TextAlign? = null,
  lineLimit: Int = Int.MAX_VALUE,
  minimumScaleFactor: Double = 1.0,
  tracking: Double = 0.0,
  lineSpacing: Double? = null,
  shadow: androidx.compose.ui.graphics.Shadow? = null,
) {
  val density = LocalDensity.current
  val points = if (font.isTextStyle) font.size * LocalDynamicTypeScale.current else font.size
  val size = with(density) { points.dp.toSp() }
  val style = TextStyle(
    color = color,
    fontSize = size,
    fontFamily = font.fontFamily,
    fontWeight = font.fontWeight,
    fontStyle = font.fontStyle,
    fontFeatureSettings = if (font.monospacedDigits) "tnum" else null,
    letterSpacing = if (tracking != 0.0 && points > 0) (tracking / points).em else TextStyle.Default.letterSpacing,
    lineHeight = lineSpacing?.let { with(density) { (points * 1.2 + it).dp.toSp() } } ?: TextStyle.Default.lineHeight,
    textAlign = alignment ?: TextAlign.Unspecified,
    // Each string reads the way its own letters say, as on iOS: "3-Bet" in an Arabic layout is
    // still "3-Bet", not "Bet-3"; and one with no letters at all reads left to right, so "+1,000"
    // stays "+1,000".
    textDirection = androidx.compose.ui.text.style.TextDirection.ContentOrLtr,
    shadow = shadow,
  )
  if (minimumScaleFactor < 1.0) {
    BasicText(
      text, modifier, style, maxLines = lineLimit, softWrap = lineLimit != 1, overflow = TextOverflow.Ellipsis,
      autoSize = TextAutoSize.StepBased(minFontSize = size * minimumScaleFactor.toFloat(), maxFontSize = size, stepSize = size * 0.02f),
    )
  } else {
    BasicText(text, modifier, style, maxLines = lineLimit, softWrap = lineLimit != 1, overflow = TextOverflow.Ellipsis)
  }
}

/// `onTapGesture`: a tap, with no ripple and nothing drawn — the app's buttons show a press their
/// own way.
fun Modifier.onTapGesture(enabled: Boolean = true, action: () -> Unit): Modifier = composed {
  clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, enabled = enabled, onClick = action)
}

/// A button drawn by `content`, which is told whether a finger is on it: SwiftUI's `Button` with a
/// `ButtonStyle` that reads `configuration.isPressed`.
@Composable
fun PressableButton(action: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, content: @Composable (isPressed: Boolean) -> Unit) {
  var pressed by remember { mutableStateOf(false) }
  val onTap by rememberUpdatedState(action)
  Box(
    modifier.pointerInput(enabled) {
      if (!enabled) return@pointerInput
      detectTapGestures(
        onPress = {
          pressed = true
          tryAwaitRelease()
          pressed = false
        },
        onTap = { onTap() },
      )
    },
    propagateMinConstraints = true,
  ) { content(pressed && enabled) }
}

/// `onChange(of:)`: `action` with the old value and the new, each time `value` changes — not for
/// the value it starts with.
@Composable
fun <T> OnChange(value: T, action: suspend (old: T, new: T) -> Unit) {
  var last by remember { mutableStateOf(value) }
  LaunchedEffect(value) {
    val old = last
    if (old != value) {
      last = value
      action(old, value)
    }
  }
}

/// SwiftUI's `shadow(color:radius:x:y:)`: a shadow of whatever the view draws, any shape, words
/// included. `radius`, `x` and `y` in points. On Android 12 and later; nothing before it.
fun Modifier.shadow(color: Color = Color.Black.copy(alpha = 0.33f), radius: Double, x: Double = 0.0, y: Double = 0.0): Modifier = composed {
  if (Build.VERSION.SDK_INT < 31 || color.alpha == 0f) return@composed this
  val density = LocalDensity.current.density
  graphicsLayer {
    val blur = GraphicsContext.androidBlurRadius(radius * density).coerceAtLeast(0.01f)
    val tinted = RenderEffect.createColorFilterEffect(android.graphics.BlendModeColorFilter(color.toArgb(), android.graphics.BlendMode.SRC_IN))
    val blurred = RenderEffect.createBlurEffect(blur, blur, tinted, android.graphics.Shader.TileMode.DECAL)
    val moved = RenderEffect.createOffsetEffect((x * density).toFloat(), (y * density).toFloat(), blurred)
    val content = RenderEffect.createOffsetEffect(0f, 0f)
    renderEffect = RenderEffect.createBlendModeEffect(moved, content, android.graphics.BlendMode.SRC_OVER).asComposeRenderEffect()
    clip = false
  }
}

/// SwiftUI's `blur(radius:)`, the radius in points as the Swift has it. Android 12 and later.
fun Modifier.blur(radius: Double): Modifier = composed {
  if (Build.VERSION.SDK_INT < 31 || radius <= 0) return@composed this
  val density = LocalDensity.current.density
  graphicsLayer {
    val blur = GraphicsContext.androidBlurRadius(radius * density)
    renderEffect = RenderEffect.createBlurEffect(blur, blur, android.graphics.Shader.TileMode.DECAL).asComposeRenderEffect()
    clip = false
  }
}

/// SwiftUI's `mask`: the view shown only where `mask` draws, as opaque as it draws there.
fun Modifier.mask(mask: ContentDrawScope.() -> Unit): Modifier =
  graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
    drawContent()
    drawContext.canvas.saveLayer(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height), androidx.compose.ui.graphics.Paint().apply { blendMode = androidx.compose.ui.graphics.BlendMode.DstIn })
    mask()
    drawContext.canvas.restore()
  }

/// SwiftUI's `drawingGroup()`: the view flattened into one picture before it's laid in.
fun Modifier.drawingGroup(): Modifier = graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
