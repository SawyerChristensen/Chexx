package com.owlorchard.hexchess

import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import kotlin.math.ceil

/// SwiftUI's `Font`, as far as the app uses it: the system's face at a size and weight, in one of
/// its designs, and the named text styles at the sizes iOS gives them at its default text size.
///
///     .system(size: 17, weight: .heavy, design: .rounded)   Font.system(17.0, Font.Weight.heavy, Font.Design.rounded)
///     .caption.weight(.semibold)                            Font.caption.weight(Font.Weight.semibold)
data class Font(
  val size: Double,
  val weight: Weight = Weight.regular,
  val design: Design = Design.default,
  val italic: Boolean = false,
  val monospacedDigits: Boolean = false,
  /// One of the named text styles (`.caption`, `.headline`…), which follow the text size the
  /// screen is drawn at (`LocalDynamicTypeScale`); a font made with `system(size:)` never does.
  val isTextStyle: Boolean = false,
) {
  enum class Weight(val value: Int) {
    ultraLight(100), thin(200), light(300), regular(400), medium(500), semibold(600), bold(700), heavy(800), black(900)
  }

  enum class Design { default, rounded, serif, monospaced }

  fun weight(weight: Weight) = copy(weight = weight)
  fun bold() = copy(weight = Weight.bold)
  fun italic() = copy(italic = true)
  fun monospacedDigit() = copy(monospacedDigits = true)

  /// Android's face for this font. One place, so the faces the app ships can change in it.
  val typeface: Typeface
    get() = Typeface.create(
      when (design) {
        Design.default, Design.rounded -> Typeface.DEFAULT
        Design.serif -> Typeface.SERIF
        Design.monospaced -> Typeface.MONOSPACE
      },
      weight.value, italic,
    )

  val fontFamily: FontFamily
    get() = when (design) {
      Design.default, Design.rounded -> FontFamily.Default
      Design.serif -> FontFamily.Serif
      Design.monospaced -> FontFamily.Monospace
    }

  val fontWeight: FontWeight get() = FontWeight(weight.value)
  val fontStyle: FontStyle get() = if (italic) FontStyle.Italic else FontStyle.Normal

  companion object {
    fun system(size: Double, weight: Weight = Weight.regular, design: Design = Design.default) = Font(size, weight, design)

    val largeTitle = Font(34.0, isTextStyle = true)
    val title = Font(28.0, isTextStyle = true)
    val title2 = Font(22.0, isTextStyle = true)
    val title3 = Font(20.0, isTextStyle = true)
    val headline = Font(17.0, Weight.semibold, isTextStyle = true)
    val body = Font(17.0, isTextStyle = true)
    val callout = Font(16.0, isTextStyle = true)
    val subheadline = Font(15.0, isTextStyle = true)
    val footnote = Font(13.0, isTextStyle = true)
    val caption = Font(12.0, isTextStyle = true)
    val caption2 = Font(11.0, isTextStyle = true)
  }
}

/// Words for a `GraphicsContext` to draw: SwiftUI's `Text` as a `Canvas` takes it.
///
///     context.draw(Text("OPEN").font(.system(size: 9, weight: .bold)).foregroundStyle(c), at: p)
///     context.draw(CanvasText("OPEN", Font.system(9.0, Font.Weight.bold), c), at = p)
data class CanvasText(
  val string: String,
  val font: Font = Font.body,
  val color: Color = Color.White,
  /// Extra room between letters, in points (`tracking`, `kerning`).
  val tracking: Double = 0.0,
  /// The widest a line may run before it wraps; null for one line however long.
  val width: Double? = null,
  val alignment: Layout.Alignment = Layout.Alignment.ALIGN_CENTER,
)

/// A `CanvasText` measured, ready to draw: what `context.resolve` hands back.
class ResolvedText internal constructor(val text: CanvasText) {
  private val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG or TextPaint.SUBPIXEL_TEXT_FLAG).apply {
    typeface = text.font.typeface
    textSize = text.font.size.toFloat()
    setColor(text.color.value.toLong())
    if (text.tracking != 0.0 && text.font.size > 0) letterSpacing = (text.tracking / text.font.size).toFloat()
    if (text.font.monospacedDigits) fontFeatureSettings = "tnum"
  }
  private val layout: StaticLayout by lazy {
    val wrap = text.width?.let { ceil(it).toInt() } ?: ceil(Layout.getDesiredWidth(text.string, paint).toDouble()).toInt()
    StaticLayout.Builder.obtain(text.string, 0, text.string.length, paint, maxOf(wrap, 0))
      .setAlignment(if (text.width == null) Layout.Alignment.ALIGN_NORMAL else text.alignment)
      .setIncludePad(false)
      .build()
  }

  /// The text's size in points. `in` is there for the Swift's `measure(in:)`; a width to wrap in
  /// goes on the `CanvasText`.
  fun measure(@Suppress("UNUSED_PARAMETER") size: CGSize? = null): CGSize {
    var width = 0f
    for (line in 0 until layout.lineCount) width = maxOf(width, layout.getLineWidth(line))
    return CGSize((if (text.width != null) layout.width.toFloat() else width).toDouble(), layout.height.toDouble())
  }

  /// From the top of the text down to its first line's baseline.
  val firstBaseline: Double get() = layout.getLineBaseline(0).toDouble()

  internal fun draw(canvas: android.graphics.Canvas, opacity: Double, blendMode: android.graphics.BlendMode) {
    paint.alpha = (text.color.alpha * opacity.coerceIn(0.0, 1.0) * 255).toInt()
    paint.blendMode = blendMode
    layout.draw(canvas)
  }
}
