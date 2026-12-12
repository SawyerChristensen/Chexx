package com.owlorchard.hexchess

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.GlobalPositionAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.TraversableNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.findNearestAncestor
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.unit.toSize
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.sqrt

/// The Play tab's pages turn into one another rather than one fading out and the next fading in.
/// Every page keeps the main menu's shape, a big filled button over a pair (`MenuSlot`), and the
/// buttons that stand in the same place turn into one another, as Pocket Poker's bars do: the
/// button stays, and only its words change. Single Player becomes a page's New Game and Online its
/// Resume; on the Online page they are Random Match, Host and Join, and Host and Join turn them
/// over again (Game Code; Enter Code and Bluetooth). Pass & Play becomes a page's Back where it
/// has one (`MenuBackButton`), and elsewhere fades. The logo shrinks and grows on its own, being
/// the same view on every page, and its title turns into the next page's name on its own too
/// (`MenuTitle`).
///
/// A button marks itself with `morphs(as)`, naming the place it stands in; anything else on a page
/// is marked `fadesAsPageLeaves()`. Opening a page (`PlayTab`), the next page is put under this
/// one, its buttons on these buttons' shapes with their words out of sight. Then, in one short
/// animation, the old page leaves its shapes to the new page's and both glide as one to the new
/// places, the old words blurring out over the new words blurring in. Whatever has no counterpart
/// fades out first, or in last. At no moment are two of a button's shapes on the screen, and its
/// words never leave it blank. Both pages are on screen, and live, for the whole turn.
///
/// The words are whatever a button's face holds (`MenuButtonFace`): a title, a game's code, a
/// spinner.
///
/// ANDROID: SwiftUI's `matchedGeometryEffect` and its environment are one object here, the
/// `MenuTurn` that `PlayTab` keeps: every marked button tells it where it stands
/// (`MenuMorphNode`), and while a page turns each draws itself on its way between its own place
/// and its counterpart's, by the turn's one clock. A button has a counterpart where both pages
/// have one in its place, which is what the Swift's `slots(on:)` works out by hand.

/// Where a button stands on a Play page, each named for the main menu's button there.
enum class MenuSlot {
  /// The big filled button on top: Single Player; New Game, Random Match, Game Code, Enter Code.
  featured,

  /// The left of the pair under it: Pass & Play; Host on the Online page, or a page's own Back.
  leading,

  /// The right of the pair: Online; Resume, Join, Bluetooth.
  trailing,
}

/// Marks this as the button standing in `slot` (see `MenuSlot`), which turns into the button in
/// the same place on the next page; nil marks nothing, and fades like the rest of the page.
fun Modifier.morphs(`as`: MenuSlot?): Modifier = this then MenuMorphElement(`as`)

/// Fades out as the page leaves, ahead of the buttons that turn into the next page's, and in as
/// the next page comes.
fun Modifier.fadesAsPageLeaves(): Modifier = this then MenuMorphElement(null)

/// The Play tab's page turn, which its buttons follow; `PlayTab` sets it. Nil anywhere else, where
/// `morphs(as)` does nothing.
val LocalMenuTurn = compositionLocalOf<MenuTurn?> { null }

/// The page a button is on, of the two on screen while one turns into the other (`MenuPageStack`).
val LocalMenuPage = compositionLocalOf<PlayTab.Page?> { null }

/// A `@Preview`'s: a turn held part of the way, `at` seconds in, from the page `from`, to look at.
data class MenuTurnHeld(val from: PlayTab.Page, val at: Double)

val LocalMenuTurnHeld = compositionLocalOf<MenuTurnHeld?> { null }

/// One page of the Play tab turning into the next: the Swift's `leavingPage`, `isTurned` and
/// `goesDeeper`, and the clock every part of the turn is drawn by.
class MenuTurn {
  /// While a page comes in: the page it replaces, on screen over it until the turn is done.
  var leaving: PlayTab.Page? by mutableStateOf(null)
    private set

  /// The page coming in, while one is.
  var coming: PlayTab.Page? by mutableStateOf(null)
    private set

  /// The page coming in is further from the main menu than the one it replaces (`MenuTitle`).
  var goesDeeper: Boolean by mutableStateOf(true)
    private set

  /// Seconds into the turn.
  var elapsed: Float by mutableFloatStateOf(0f)
    private set

  val isTurning: Boolean get() = leaving != null

  /// How far the buttons are from the leaving page's places (0) to the new page's (1): the Swift's
  /// `.snappy(duration: 0.3)`, a spring. 1 while no page turns.
  val glide: Float get() = if (leaving == null) 1f else spring(elapsed)

  /// How much shows of what leaves with no counterpart: gone early in the turn
  /// (`menuFadeOut`, `.easeOut(duration: 0.1)`)...
  val fadeOut: Float get() = if (leaving == null) 1f else 1f - easeOut.transform((elapsed / 0.1f).coerceIn(0f, 1f))

  /// ...and of what comes with none: back late in it (`menuFadeIn`,
  /// `.easeOut(duration: 0.16).delay(0.08)`).
  val fadeIn: Float get() = if (leaving == null) 1f else easeOut.transform(((elapsed - 0.08f) / 0.16f).coerceIn(0f, 1f))

  /// `to` comes in over `from`: both are on screen until `run` is done.
  fun begin(from: PlayTab.Page, to: PlayTab.Page, at: Double = 0.0) {
    goesDeeper = to.depth > from.depth
    elapsed = at.toFloat()
    coming = to
    leaving = from
  }

  /// Plays the turn that `begin` set up, frame by frame, and drops the page that left.
  suspend fun run() {
    try {
      val start = withFrameNanos { it }
      while (true) {
        val now = withFrameNanos { it }
        val seconds = (now - start) / 1e9f
        if (seconds >= duration) break
        elapsed = seconds
      }
    } finally {
      end()
    }
  }

  fun end() {
    leaving = null
    coming = null
    elapsed = 0f
  }

  // MARK: - Where the buttons stand

  /// Where a page's button in a slot stands, in the window, and whose word that is.
  internal class Place(val rect: Rect, val owner: Any)

  private data class Standing(val page: PlayTab.Page, val slot: MenuSlot)

  private val places = mutableStateMapOf<Standing, Place>()

  internal fun place(page: PlayTab.Page, slot: MenuSlot): Rect? = places[Standing(page, slot)]?.rect

  internal fun stand(page: PlayTab.Page, slot: MenuSlot, rect: Rect, owner: Any) {
    val key = Standing(page, slot)
    val known = places[key]
    if (known == null || known.rect != rect || known.owner !== owner) places[key] = Place(rect, owner)
  }

  /// The button is gone. Not if another has taken its place on the page since, as Join's code
  /// takes Enter Code's.
  internal fun leave(page: PlayTab.Page, slot: MenuSlot, owner: Any) {
    val key = Standing(page, slot)
    if (places[key]?.owner === owner) places.remove(key)
  }

  companion object {
    /// How long a page takes to turn into the next.
    const val duration: Float = 0.3f

    private val easeOut = CubicBezierEasing(0f, 0f, 0.58f, 1f)

    /// SwiftUI's `.snappy(duration: 0.3)` at `seconds`: a spring of that period, damped to 0.85.
    fun spring(seconds: Float): Float {
      val damping = 0.85
      val natural = 2 * PI / duration
      val damped = natural * sqrt(1 - damping * damping)
      val t = seconds.toDouble().coerceAtLeast(0.0)
      val away = exp(-damping * natural * t) * (cos(damped * t) + damping * natural / damped * sin(damped * t))
      return (1 - away).toFloat()
    }
  }
}

private data class MenuMorphElement(val slot: MenuSlot?) : ModifierNodeElement<MenuMorphNode>() {
  override fun create() = MenuMorphNode(slot)

  override fun update(node: MenuMorphNode) {
    node.change(slot)
  }
}

/// One marked button, or anything else on a page that fades: tells the turn where it stands, and
/// while its page comes or goes draws itself on its way.
internal class MenuMorphNode(private var slot: MenuSlot?) :
  Modifier.Node(), DrawModifierNode, GlobalPositionAwareModifierNode, CompositionLocalConsumerModifierNode, TraversableNode {
  override val traverseKey: Any get() = TraverseKey

  /// What this told the turn, to take back.
  private var stood: Triple<MenuTurn, PlayTab.Page, MenuSlot>? = null

  fun change(slot: MenuSlot?) {
    if (slot == this.slot) return
    forget()
    this.slot = slot
    invalidateDraw()
  }

  override fun onGloballyPositioned(coordinates: LayoutCoordinates) {
    val turn = currentValueOf(LocalMenuTurn) ?: return
    val page = currentValueOf(LocalMenuPage) ?: return
    val slot = slot ?: return
    turn.stand(page, slot, Rect(coordinates.positionInRoot(), coordinates.size.toSize()), owner = this)
    stood = Triple(turn, page, slot)
  }

  override fun onDetach() {
    forget()
  }

  private fun forget() {
    stood?.let { (turn, page, slot) -> turn.leave(page, slot, owner = this) }
    stood = null
  }

  /// What the turn under way makes of this: nothing where none is.
  private sealed interface Part {
    /// A button with a counterpart: `toward` of the way to it, by `offset` in all.
    class Glides(val offset: Offset, val toward: Float, val isGoing: Boolean) : Part

    /// Anything else: this much of it shows.
    class Fades(val opacity: Float) : Part
  }

  private fun part(): Part? {
    val turn = currentValueOf(LocalMenuTurn) ?: return null
    val page = currentValueOf(LocalMenuPage) ?: return null
    val leaving = turn.leaving ?: return null
    val coming = turn.coming ?: return null
    val isGoing = page == leaving
    if (!isGoing && page != coming) return null
    val slot = slot
    val mine = slot?.let { turn.place(page, it) }
    val theirs = slot?.let { turn.place(if (isGoing) coming else leaving, it) }
    if (mine == null || theirs == null) return Part.Fades(if (isGoing) turn.fadeOut else turn.fadeIn)
    val glide = turn.glide
    return Part.Glides(offset = theirs.topLeft - mine.topLeft, toward = if (isGoing) glide else 1f - glide, isGoing = isGoing)
  }

  /// How far out of sight this button's words are, 0 to 1 (the Swift's `menuWordsHidden`): on
  /// their way out with the page, or still to come in.
  fun wordsHidden(): Float = (part() as? Part.Glides)?.toward?.coerceIn(0f, 1f) ?: 0f

  /// This button's shape is gone at once: the button taking its place draws its own beneath (the
  /// Swift's `menuFacesHandedOver`).
  fun handsFaceOver(): Boolean = (part() as? Part.Glides)?.isGoing == true

  override fun ContentDrawScope.draw() {
    when (val part = part()) {
      null -> drawContent()
      is Part.Glides -> translate(part.offset.x * part.toward, part.offset.y * part.toward) { this@draw.drawContent() }
      is Part.Fades -> when {
        part.opacity >= 1f -> drawContent()
        part.opacity > 0f -> drawIntoCanvas { canvas ->
          canvas.saveLayer(Rect(Offset.Zero, size).inflate(size.minDimension), Paint().apply { alpha = part.opacity })
          drawContent()
          canvas.restore()
        }
      }
    }
  }

  companion object {
    object TraverseKey
  }
}

/// The marked button this is drawn in, if it is in one.
internal fun DelegatableNode.nearestMenuMorph(): MenuMorphNode? = findNearestAncestor(MenuMorphNode.Companion.TraverseKey) as? MenuMorphNode
