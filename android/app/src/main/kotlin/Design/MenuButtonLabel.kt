package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.node.requireGraphicsContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.abs

/// The sizes and styles of the menu's hexagon-ended buttons: the iPhone's, number for number
/// (Sawyer, December 2026: the first Android buttons were Material's rounded ones, and he asked
/// for the buttons the iPhone has).
///
/// One filled button per page is the thing to press; the rest are outlined. Every button is the
/// same height; `large` is the main button's lettering, `regular` that of the ones beside or under
/// it, which is smaller to fit two side by side. All of it is a phone's size, times `LocalMenuScale`.
object MenuButtonLabel {
  enum class Size {
    large, regular;

    val fontSize: Double get() = if (this == large) 30.0 else 24.0
  }

  enum class Style { filled, outlined }

  const val height: Double = 66.0

  /// The widest the menu's buttons and pickers get (`PlayTab` holds them to it). A label fills
  /// the width it is offered, so the buttons and pickers line up, and on a phone they span the
  /// screen less a margin: wide enough for Pass & Play beside Online at full size.
  const val width: Double = 380.0

  /// How blurred a button's words are while out of sight, as a page turns (`MenuMorph`), on a
  /// phone.
  internal const val wordsBlur: Double = 8.0
}

/// The words on one of the menu's hexagon-ended buttons, with a symbol before them if it has one
/// (Back's chevron). It takes no press itself: it is the label of a `MenuButton`, as the Swift's
/// is of a `Button`.
///
///     Button { open(.online) } label: { MenuButtonLabel("Online", size: .regular, style: .outlined) }
///     MenuButton(action = { open(Page.online) }) { MenuButtonLabel(L("Online"), size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined) }
///
/// `isWaiting`: the button waits on something: a spinner in the words' place, on the button's own
/// shape. Only on a filled button, whose words' colour it takes.
@Composable
fun MenuButtonLabel(
  title: String,
  systemImage: String? = null,
  size: MenuButtonLabel.Size = MenuButtonLabel.Size.large,
  style: MenuButtonLabel.Style = MenuButtonLabel.Style.filled,
  isWaiting: Boolean = false,
  modifier: Modifier = Modifier,
) {
  val scale = LocalMenuScale.current
  MenuButtonFace(style = style, modifier = modifier) {
    Row(
      modifier = Modifier.alpha(if (isWaiting) 0f else 1f),
      horizontalArrangement = Arrangement.spacedBy((6 * scale).dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      if (systemImage != null) {
        Symbol(systemImage, size = size.fontSize * 0.75 * scale, color = LocalContentColor.current, weight = Font.Weight.semibold)
      }
      MenuWords(title, size = size.fontSize * scale, weight = FontWeight.SemiBold)
    }
    if (isWaiting) MenuButtonSpinner()
  }
}

/// One line of the menu's lettering that shrinks to fit the room it has (the Swift's
/// `minimumScaleFactor(0.6)`), in the colour of what it stands on. The menu's lettering is the
/// serif, as the iPhone's is (`design: .serif`); `design` is for the few lines that are not.
///
/// `size` is in points, as the Swift's `.system(size:)` is, which the phone's text size does not
/// change: the menu's sizes are fitted to its buttons.
///
/// ANDROID: the serif's line stands as tall as the iPhone's does (New York's, 1.193 of the size),
/// its baseline where the iPhone's is, not as Android's serif would by itself, which is a seventh
/// taller: a caption over a picker, and so the page, keep the iPhone's heights (`MenuLettering`).
@Composable
fun MenuWords(
  text: String,
  size: Double,
  weight: FontWeight = FontWeight.SemiBold,
  modifier: Modifier = Modifier,
  color: Color = LocalContentColor.current,
  design: Font.Design = Font.Design.serif,
) {
  val density = LocalDensity.current
  val isSerif = design == Font.Design.serif
  val alignment = remember(weight, isSerif) {
    if (isSerif) MenuLettering.alignment(weight) else LineHeightStyle.Alignment.Proportional
  }
  BasicText(
    text = text,
    modifier = modifier,
    style = TextStyle(
      color = color, fontSize = with(density) { size.dp.toSp() }, fontWeight = weight, textAlign = TextAlign.Center,
      fontFamily = if (isSerif) FontFamily.Serif else FontFamily.Default,
      lineHeight = if (isSerif) MenuLettering.lineHeight.em else TextUnit.Unspecified,
      lineHeightStyle = LineHeightStyle(alignment = alignment, trim = LineHeightStyle.Trim.None),
      platformStyle = PlatformTextStyle(includeFontPadding = false),
    ),
    maxLines = 1,
    softWrap = false,
    overflow = TextOverflow.Ellipsis,
    autoSize = TextAutoSize.StepBased(
      minFontSize = with(density) { (size * 0.6).dp.toSp() }, maxFontSize = with(density) { size.dp.toSp() }, stepSize = 0.5.sp,
    ),
  )
}

/// The iPhone's serif (New York), by its size: what the menu's own lines are laid out to, whatever
/// Android's serif measures.
object MenuLettering {
  /// How tall a line stands.
  const val lineHeight: Double = 1.193

  /// From the top of a line down to its baseline.
  const val ascent: Double = 0.951

  /// Where Android's serif of `weight` stands in such a line for its baseline to be the iPhone's:
  /// how much of the height the line is short of the font's own comes off the top.
  internal fun alignment(weight: FontWeight): LineHeightStyle.Alignment {
    val face = Font.system(100.0, Font.Weight.entries.minBy { abs(it.value - weight.weight) }, Font.Design.serif).typeface
    val metrics = android.graphics.Paint().apply {
      typeface = face
      textSize = 100f
    }.fontMetrics
    val over = -metrics.ascent / 100.0 - ascent
    val spare = (metrics.descent - metrics.ascent) / 100.0 - lineHeight
    if (abs(spare) < 0.01) return LineHeightStyle.Alignment.Proportional
    return LineHeightStyle.Alignment((over / spare).coerceIn(0.0, 1.0).toFloat())
  }
}

/// A filled button while it waits on something: a spinner where its words were, in the colour of
/// a filled button's words.
@Composable
fun MenuButtonSpinner(modifier: Modifier = Modifier) {
  val scale = LocalMenuScale.current
  CircularProgressIndicator(
    modifier = modifier.size((22 * scale).dp),
    color = LocalContentColor.current,
    strokeWidth = (2.5 * scale).dp,
    trackColor = Color.Transparent,
  )
}

/// A filled button's face while a page waits on someone: what it is doing, with a spinner unless it
/// has given up, over a line on what to do. Join looking nearby.
@Composable
fun MenuStatusFace(title: String, caption: String, isBusy: Boolean = true, modifier: Modifier = Modifier) {
  val scale = LocalMenuScale.current
  MenuButtonFace(style = MenuButtonLabel.Style.filled, modifier = modifier.clearAndSetSemantics { }) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy((2 * scale).dp)) {
      Row(horizontalArrangement = Arrangement.spacedBy((8 * scale).dp), verticalAlignment = Alignment.CenterVertically) {
        if (isBusy) MenuButtonSpinner(Modifier.size((16 * scale).dp))
        MenuWords(title, size = 24 * scale)
      }
      MenuWords(caption, size = 13 * scale, weight = FontWeight.Medium, modifier = Modifier.alpha(0.85f), design = Font.Design.default)
    }
  }
}

/// The shape, height and colours of a menu button, around any label: `MenuButtonLabel`'s words, or
/// a game's code. The Swift's `menuButtonFace(_:)`, which is a modifier there; here it holds its
/// label, so as to hand it the words' colour (`LocalContentColor`).
///
/// Filled, it is the accent, with white words, or in dark mode words in the colour the button
/// stands on, cut out of the accent: white on the beige read too faintly there (Sawyer, December
/// 2026). Outlined, it is the colour it stands on inside the accent's outline, with the darkened
/// accent's words, or in dark mode white, which reads better on black than the accent did.
///
/// While a page turns into the next (`MenuMorph`), the words of a button with a counterpart there
/// blur out of sight, or in, and a button leaving its place to the next page's draws no shape.
@Composable
fun MenuButtonFace(style: MenuButtonLabel.Style, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
  val scale = LocalMenuScale.current
  val theme = LocalAppTheme.current
  val isDark = isSystemInDarkTheme()
  val standsOn = MenuBackground.color(dark = isDark, raised = LocalMenuIsRaised.current)
  val filled = style == MenuButtonLabel.Style.filled
  val words = when {
    filled -> if (isDark) standsOn else Color.White
    else -> if (isDark) Color.White else theme.words(dark = false)
  }
  Box(
    modifier = modifier
      .fillMaxWidth()
      .height((MenuButtonLabel.height * scale).dp)
      .then(MenuFaceElement(filled = filled, accent = theme.accent, standsOn = standsOn, scale = scale.toFloat()))
      // Clear of the pointed ends, which take a quarter of the height on each side; the letters
      // sit in the middle, where the ends are narrowest, so no more than that.
      .padding(horizontal = (MenuButtonLabel.height * scale / 4).dp),
    contentAlignment = Alignment.Center,
  ) {
    CompositionLocalProvider(LocalContentColor provides words) { content() }
  }
}

private data class MenuFaceElement(val filled: Boolean, val accent: Color, val standsOn: Color, val scale: Float) :
  ModifierNodeElement<MenuFaceNode>() {
  override fun create() = MenuFaceNode(filled, accent, standsOn, scale)

  override fun update(node: MenuFaceNode) {
    node.filled = filled
    node.accent = accent
    node.standsOn = standsOn
    node.scale = scale
    node.invalidateDraw()
  }
}

/// Draws a button's shape under its words, and the words blurred away while a page's turn has
/// them out of sight (the Swift's `menuWordsHidden`, `menuFacesHandedOver`).
private class MenuFaceNode(var filled: Boolean, var accent: Color, var standsOn: Color, var scale: Float) :
  Modifier.Node(), DrawModifierNode {
  /// The words, drawn apart from the shape while they are blurred.
  private var words: GraphicsLayer? = null

  override fun ContentDrawScope.draw() {
    val morph = nearestMenuMorph()
    if (morph?.handsFaceOver() != true) drawFace()
    val hidden = morph?.wordsHidden() ?: 0f
    if (hidden <= 0f) {
      drawContent()
      return
    }
    if (hidden >= 1f) return
    val layer = words ?: requireGraphicsContext().createGraphicsLayer().also { words = it }
    layer.record { this@draw.drawContent() }
    layer.alpha = 1f - hidden
    // ANDROID: blurred on Android 12 and later; before it the words only fade.
    val blur = GraphicsContext.androidBlurRadius((MenuButtonLabel.wordsBlur * scale * hidden).dp.toPx().toDouble())
    layer.renderEffect = BlurEffect(blur, blur, TileMode.Decal)
    drawLayer(layer)
  }

  private fun ContentDrawScope.drawFace() {
    val shape = HexagonEdgeRectangleShape()
    if (filled) {
      drawOutline(shape.createOutline(size, layoutDirection, this), accent)
    } else {
      drawOutline(shape.createOutline(size, layoutDirection, this), standsOn)
      // The outline is two points wide and wholly inside the button: drawn a point in.
      val inset = (1 * scale).dp.toPx()
      translate(left = inset, top = inset) {
        val inner = Size(size.width - 2 * inset, size.height - 2 * inset)
        drawOutline(shape.createOutline(inner, layoutDirection, this), accent, style = Stroke(width = (2 * scale).dp.toPx()))
      }
    }
  }

  override fun onDetach() {
    words?.let { requireGraphicsContext().releaseGraphicsLayer(it) }
    words = null
  }
}
