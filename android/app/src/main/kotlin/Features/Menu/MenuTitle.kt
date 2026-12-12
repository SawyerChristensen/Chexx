package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlin.math.roundToInt

/// The title under the king, which names the page: "Hex Chess" on the main menu, and on a submenu
/// the words on the button that opened it, "Single Player" or "Host" (Sawyer, December 2026). Once
/// Host has made a game, the game's code is there in Host's place, for the friend to type in
/// (`HostMenu`). As a page turns into the next (`PlayTab`), the old name's letters blur away one
/// after another from the first, and the new name's blur in after them: rising into place going
/// away from the main menu, as the old name rises out of it, and dropping into place coming back.
/// Host turns into the code in the same way, rising.
///
/// The title breathes, slowly growing and shrinking, on every page and through every turn. The
/// breath is the scale of the stack of names, and a turn is drawn inside each name
/// (`MenuTitleLetters`), so the two never animate one value and the breath goes on unbroken. It
/// holds still, at its own size, with the system's animations removed, Low Motion or Battery
/// Saver on (Sawyer, December 2026), and stops while the title is off screen: another tab, or a
/// game in the menu's place.
///
/// Both names are on screen, and live, for the whole turn, as the pages are, and the old one is
/// dropped when the turn is done. The stack is as tall as the shown name and as wide as the widest
/// page's name: where the logo stands beside the buttons, they do not move over as the name gets
/// longer or shorter.
///
/// ANDROID: the names are drawn by hand (`MenuTitleLetters`), a letter at a time, as the Swift's
/// `TextRenderer` draws them, in lines as tall as the iPhone's serif stands (`MenuLettering`).
/// Battery Saver is read as the title comes on screen, not while it is.
@Composable
fun MenuTitle(
  /// The page named, whose name the layout is sized to.
  shown: PlayTab.Page,
  /// The code of the game Host made, which names Host's page once there is one.
  code: String?,
  arrangement: MenuArrangement,
  /// The title's size on either page of a turn, for `MenuHeader`.
  size: MenuPartSize,
  modifier: Modifier = Modifier,
) {
  val scale = LocalMenuScale.current
  val turn = LocalMenuTurn.current
  val held = LocalMenuTurnHeld.current
  val isDark = isSystemInDarkTheme()
  val lowMotion by rememberSetting(SharedSetting.lowMotionEnabled)
  val reduceMotion = LocalReduceMotion.current || remember { MotionSettings.isReduceMotionEnabled }
  val isLowPower = remember { MotionSettings.isLowPowerModeEnabled }
  /// A `@Preview` is one picture: the title at its own size in it.
  val isPicture = LocalInspectionMode.current
  /// The code has taken Host's place. A moment after the code comes, so that its name is first
  /// drawn out of sight and then turns in, as a page's name does.
  var showsCode by remember { mutableStateOf(false) }
  LaunchedEffect(code) { showsCode = code != null }

  /// On screen: each page's name, and Host's code while Host's page is.
  val leaving = turn?.leaving?.takeIf { it != shown }
  val pages = listOfNotNull(shown, leaving)
  val names = pages.map { MenuTitleName.Page(it) } +
    (if (code != null && PlayTab.Page.host in pages) listOf(MenuTitleName.Code(code)) else emptyList())
  /// The name shown, which the layout is sized to.
  val shownName = if (shown == PlayTab.Page.host && showsCode && code != null) MenuTitleName.Code(code) else MenuTitleName.Page(shown)
  val startName = leaving?.let { MenuTitleName.Page(it) } ?: shownName
  val goesDeeper = turn?.goesDeeper ?: true

  /// Smaller over the single-player page, as the king is (`logoIsFull`).
  fun fontSize(of: MenuTitleName): Double = (if (of.page.logoIsFull(`in` = arrangement)) 40 else 30) * scale
  val words = remember(AppleStrings.language) { PlayTab.Page.allCases.associateWith { it.title } }
  fun text(of: MenuTitleName): String = when (of) {
    is MenuTitleName.Page -> words[of.page] ?: of.page.title
    is MenuTitleName.Code -> of.code
  }

  // Held still: with the system's animations removed, Low Motion or Battery Saver on.
  // ANDROID: and under UI test, where a breath that never ends would keep a Compose test from
  // ever finding the screen at rest.
  val isStill = reduceMotion || lowMotion || isLowPower || isPicture || AppEnvironment.isUITesting
  val breath = remember { Animatable(if (isStill) 1f else MenuTitle.breathFoot) }
  LaunchedEffect(isStill) {
    if (isStill) {
      // At once where motion is unwanted; gently in Battery Saver.
      if (reduceMotion || lowMotion || isPicture || AppEnvironment.isUITesting) breath.snapTo(1f) else breath.animateTo(1f, tween(1000, easing = MenuTitle.easeInOut))
    } else {
      // From still: down to the foot of a breath at the breath's own pace, and from there in and
      // out for good.
      if (breath.value != MenuTitle.breathFoot) breath.animateTo(MenuTitle.breathFoot, tween(1000, easing = MenuTitle.easeInOut))
      breath.animateTo(MenuTitle.breathHead, infiniteRepeatable(tween(2000, easing = MenuTitle.easeInOut), RepeatMode.Reverse))
    }
  }

  // Each name's way in or out: paced by the name, not by the turn. The old name is gone before the
  // turn is done and drops it, and the new one starts a moment after and takes a little longer.
  val drawn = names.map { name ->
    key(name) {
      val isShown = name == shownName
      val comesIn = !(reduceMotion || lowMotion) && (name is MenuTitleName.Code || turn?.leaving != null)
      val progress = remember { Animatable(if (isShown && !comesIn) 1f else 0f) }
      LaunchedEffect(isShown, reduceMotion || lowMotion) {
        when {
          reduceMotion || lowMotion -> progress.snapTo(if (isShown) 1f else 0f)
          isShown -> progress.animateTo(1f, tween(320, delayMillis = 40, easing = LinearEasing))
          else -> progress.animateTo(0f, tween(200, easing = LinearEasing))
        }
      }
      val fixed = held?.at?.toFloat()?.let { if (isShown) ((it - 0.04f) / 0.32f).coerceIn(0f, 1f) else (1f - it / 0.2f).coerceIn(0f, 1f) }
      // Where a letter is while out of sight, below its place (positive) or above. Going deeper,
      // the new name rises from below and the old one rises away; coming back, both drop. Host is
      // never left deeper, so the code rises in over it. With animations removed the letters
      // only blur.
      val lift = if (reduceMotion) 0.0 else fontSize(name) * 0.3 * (if (isShown == goesDeeper) 1 else -1)
      MenuTitleDrawn(name = name, isComing = isShown, lift = lift, progress = { fixed ?: progress.value })
    }
  }

  val letters = remember { MenuTitleLetters.Cache() }
  val ink = if (isDark) android.graphics.Color.WHITE else android.graphics.Color.BLACK
  val shownText = text(shownName)
  Layout(
    content = {},
    modifier = modifier
      .testTag(if (shownName is MenuTitleName.Code) A11y.Online.code else A11y.Menu.title)
      .semantics {
        heading()
        text = AnnotatedString(shownText)
        // Read out a letter at a time, so that it reads as a code.
        if (shownName is MenuTitleName.Code) contentDescription = shownText.toList().joinToString(" ")
      }
      .drawBehind {
        scale(breath.value) {
          drawIntoCanvas { canvas ->
            for (name in drawn) {
              val lettering = letters.of(text(name.name), sizePx = fontSize(name.name).dp.toPx(), tracking = name.name.tracking, wrap = letters.wrap)
              lettering.draw(
                canvas.nativeCanvas, width = this@drawBehind.size.width, height = this@drawBehind.size.height, color = ink,
                progress = name.progress(), isComing = name.isComing, lift = name.lift.dp.toPx(),
                blur = (fontSize(name.name) / 5).dp.toPx(),
              )
            }
          }
        }
      },
  ) { _, constraints ->
    val wrap = if (constraints.hasBoundedWidth) constraints.maxWidth else Int.MAX_VALUE / 4
    letters.wrap = wrap
    fun lettering(name: MenuTitleName) = letters.of(text(name), sizePx = fontSize(name).dp.toPx(), tracking = name.tracking, wrap = wrap)
    // Every page's name, for the width.
    val widest = (PlayTab.Page.allCases.map { MenuTitleName.Page(it) } + names).maxOf { lettering(it).width }
    val start = lettering(startName).height
    val rest = lettering(shownName).height
    val along = turn?.glide ?: 1f
    size.set(
      start = CGSize(width = (widest / density).toDouble(), height = (start / density).toDouble()),
      rest = CGSize(width = (widest / density).toDouble(), height = (rest / density).toDouble()),
    )
    layout(ceil(widest).toInt().coerceAtMost(wrap), (start + (rest - start) * along).roundToInt()) {}
  }
}

object MenuTitle {
  /// The foot and the head of a breath.
  internal const val breathFoot = 0.98f
  internal const val breathHead = 1.02f
  internal val easeInOut = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)
}

/// What the title can say: a page's name, or the code of the game Host made.
internal sealed interface MenuTitleName {
  /// The page whose size the name is drawn at.
  val page: PlayTab.Page

  /// The room between its letters, by its size: a code is spaced a little, to read as one.
  val tracking: Float

  data class Page(override val page: PlayTab.Page) : MenuTitleName {
    override val tracking: Float get() = 0f
  }

  data class Code(val code: String) : MenuTitleName {
    override val page: PlayTab.Page get() = PlayTab.Page.host
    override val tracking: Float get() = 0.08f
  }
}

/// One name on screen, coming or going.
private class MenuTitleDrawn(val name: MenuTitleName, val isComing: Boolean, val lift: Double, val progress: () -> Float)

/// What the page is called at its top: the words on the button that opens it.
val PlayTab.Page.title: String
  get() = when (this) {
    PlayTab.Page.main -> L("Hex Chess")
    PlayTab.Page.singlePlayer -> L("Single Player")
    PlayTab.Page.passAndPlay -> L("Pass & Play")
    PlayTab.Page.online -> L("Online")
    PlayTab.Page.host -> L("Host")
    PlayTab.Page.join -> L("Join")
  }

/// How many pages away from the main menu.
val PlayTab.Page.depth: Int
  get() = when (this) {
    PlayTab.Page.main -> 0
    PlayTab.Page.singlePlayer, PlayTab.Page.passAndPlay, PlayTab.Page.online -> 1
    PlayTab.Page.host, PlayTab.Page.join -> 2
  }

/// A name's letters, laid out once and drawn each on its own part of the way, from out of sight
/// (`progress` 0) to in place (1): a letter's part starts later the further on the letter is
/// (`stagger`), so the first letter comes in first and, the name going, goes first. The Swift's
/// `TextRenderer`.
internal class MenuTitleLetters(private val text: String, sizePx: Float, tracking: Float, wrap: Int) {
  private val paint = android.text.TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG or android.graphics.Paint.SUBPIXEL_TEXT_FLAG).apply {
    typeface = Font.system(sizePx.toDouble(), Font.Weight.semibold, Font.Design.serif).typeface
    textSize = sizePx
    letterSpacing = tracking
  }

  /// A line as tall as the iPhone's serif stands, and its baseline in it.
  private val lineHeight = (MenuLettering.lineHeight * sizePx).toFloat()
  private val ascent = (MenuLettering.ascent * sizePx).toFloat()

  /// One line of the name: where it is in the text, how wide, and its letters.
  private class Line(val start: Int, val end: Int, val width: Float, val isRtl: Boolean, val letters: List<Letter>)

  /// A letter, or what is drawn as one: from `start` to `end` in the text, `x` from its line's left.
  private class Letter(val start: Int, val end: Int, val x: Float)

  private val lines: List<Line> = run {
    val layout = android.text.StaticLayout.Builder.obtain(text, 0, text.length, paint, wrap.coerceAtLeast(1)).setIncludePad(false).build()
    (0 until layout.lineCount).map { index ->
      val start = layout.getLineStart(index)
      val end = layout.getLineVisibleEnd(index)
      val isRtl = layout.getParagraphDirection(index) == android.text.Layout.DIR_RIGHT_TO_LEFT
      val bidi = java.text.Bidi(text.substring(start, end), if (isRtl) java.text.Bidi.DIRECTION_RIGHT_TO_LEFT else java.text.Bidi.DIRECTION_LEFT_TO_RIGHT)
      if (bidi.isMixed || end <= start) {
        // Words of both directions in a line: the line comes and goes as one.
        return@map Line(start, end, layout.getLineWidth(index), isRtl, listOf(Letter(start, end, 0f)))
      }
      val width = paint.getRunAdvance(text, start, end, start, end, isRtl, end)
      val letters = ArrayList<Letter>()
      var offset = start
      while (offset < end) {
        // The next place a cursor may stand: a letter with its marks, or letters joined in one.
        val next = paint.getTextRunCursor(text, start, end, isRtl, offset, android.graphics.Paint.CURSOR_AFTER).let { if (it <= offset) end else it }
        val before = paint.getRunAdvance(text, start, end, start, end, isRtl, offset)
        val after = paint.getRunAdvance(text, start, end, start, end, isRtl, next)
        letters.add(Letter(offset, next, if (isRtl) width - after else before))
        offset = next
      }
      Line(start, end, width, isRtl, letters)
    }
  }

  val width: Float = lines.maxOfOrNull { it.width } ?: 0f
  val height: Float = lines.size * lineHeight

  /// Draws the name in the middle of a space of `width` by `height`.
  fun draw(
    canvas: android.graphics.Canvas, width: Float, height: Float, color: Int,
    progress: Float, isComing: Boolean, lift: Float, blur: Float,
  ) {
    if (progress <= 0f) return
    val top = (height - this.height) / 2
    val count = lines.sumOf { it.letters.size }
    val last = maxOf(count - 1, 1).toFloat()
    var index = 0
    paint.color = color
    val opaque = paint.alpha
    lines.forEachIndexed { row, line ->
      val left = (width - line.width) / 2
      val baseline = top + row * lineHeight + ascent
      for (letter in line.letters) {
        val order = (if (isComing) index else count - 1 - index) / last
        index += 1
        val own = if (progress >= 1f) 1f else ((progress - order * stagger) / (1 - stagger)).coerceIn(0f, 1f)
        if (own <= 0f) continue
        // Easing into place coming in; lifting off slowly, then faster, going.
        val away = 1 - own
        paint.alpha = (opaque * own).toInt()
        paint.maskFilter = if (away > 0f && blur > 0f) {
          android.graphics.BlurMaskFilter(GraphicsContext.androidBlurRadius((blur * away).toDouble()), android.graphics.BlurMaskFilter.Blur.NORMAL)
        } else {
          null
        }
        val y = baseline + lift * away * away
        if (line.letters.size == 1) {
          canvas.drawText(text, letter.start, letter.end, left + letter.x, y, paint)
        } else {
          canvas.drawTextRun(text, letter.start, letter.end, line.start, line.end, left + letter.x, y, line.isRtl, paint)
        }
      }
    }
    paint.maskFilter = null
    paint.alpha = opaque
  }

  /// The names laid out so far, by what they say and how large: a name is laid out once.
  class Cache {
    private data class Key(val text: String, val sizePx: Float, val tracking: Float, val wrap: Int)

    private val made = HashMap<Key, MenuTitleLetters>()

    /// The width the names were last offered, which they wrap in.
    var wrap: Int = Int.MAX_VALUE / 4

    fun of(text: String, sizePx: Float, tracking: Float, wrap: Int): MenuTitleLetters {
      if (made.size > 64) made.clear()
      return made.getOrPut(Key(text, sizePx, tracking, wrap)) { MenuTitleLetters(text, sizePx, tracking, wrap) }
    }
  }

  companion object {
    /// How much of the way the letters' starts are spread over; each letter takes the rest.
    private const val stagger = 0.5f
  }
}
