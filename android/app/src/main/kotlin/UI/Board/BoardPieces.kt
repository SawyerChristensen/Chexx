package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.VectorConverter
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/// Where the finger is, in the board's own points. Kept apart from the rest of the board's state
/// so that moving a piece redraws that piece and nothing else.
internal class DragTracker {
  var location: CGPoint? by mutableStateOf(null)
}

/// - `takeable`: the pieces the one picked up may take, which glow.
/// - `toppled`: the king checkmated, toppled.
/// - `turn`: how far the board is turned, in degrees, so the pieces can stay upright.
@Composable
internal fun BoardPieces(
  pieces: List<BoardPlacedPiece>, variant: Variant, layout: BoardLayout, lifted: Cell?, takeable: Set<Cell>,
  lastMovedTo: Cell?, hint: BoardHint?, toppled: Cell?, turn: () -> Float, drag: DragTracker,
  reducesMotion: Boolean, dark: Boolean, modifier: Modifier = Modifier,
) {
  // A piece that leaves the board (taken) fades out while the piece that took it glides in, and
  // one that comes back (a move stepped back over) fades in: the Swift's `.transition(.opacity)`.
  val memory = remember {
    object {
      var shown = pieces
      var isFirst = true
      val leaving = mutableStateListOf<BoardPlacedPiece>()
    }
  }
  val arrived: Set<Cell>
  if (memory.shown !== pieces) {
    val before = memory.shown.map { it.id }.toSet()
    val now = pieces.map { it.id }.toSet()
    arrived = if (reducesMotion) emptySet() else now - before
    if (!reducesMotion) for (old in memory.shown) if (!now.contains(old.id)) memory.leaving.add(old)
    memory.leaving.removeAll { now.contains(it.id) }
    memory.shown = pieces
  } else {
    arrived = emptySet()
  }
  val size = layout.radius * BoardTheme.pieceScale
  Box(modifier.fillMaxSize()) {
    for (gone in memory.leaving.toList()) {
      key("gone", gone.id) {
        val opacity = remember { Animatable(1f) }
        LaunchedEffect(Unit) {
          opacity.animateTo(0f, BoardTheme.slide.spec())
          memory.leaving.remove(gone)
        }
        val at = layout.center(of = gone.cell)
        Image(
          pieceImageName(piece = gone.piece, variant = variant),
          Modifier.size(size.dp).graphicsLayer {
            translationX = ((at.x - size / 2) * density).toFloat()
            translationY = ((at.y - size / 2) * density).toFloat()
            rotationZ = -turn()
            alpha = opacity.value
          },
        )
      }
    }
    for (placed in pieces) {
      key(placed.id) {
        val isLifted = placed.cell == lifted
        val isHinted = placed.cell == hint?.cell
        val isToppled = placed.cell == toppled
        BoardPiece(
          image = pieceImageName(piece = placed.piece, variant = variant),
          size = size,
          home = layout.center(of = placed.cell),
          // When the board is drawn at another size, the pieces are there at once.
          board = layout.size,
          isLifted = isLifted,
          isTakeable = takeable.contains(placed.cell),
          glowReach = layout.radius * BoardTheme.captureGlowReach,
          hint = if (isHinted) hint?.count else null,
          isToppled = isToppled,
          turn = turn,
          drag = drag,
          reducesMotion = reducesMotion,
          dark = dark,
          // Over its neighbours, which a hinted or toppling piece overlaps as it rises.
          modifier = Modifier.zIndex(if (isLifted) 2f else if (isHinted || isToppled) 1.5f else if (placed.cell == lastMovedTo) 1f else 0f),
          fadesIn = arrived.contains(placed.id),
        )
      }
    }
  }
}

/// One piece: its picture, where it stands or where the finger has it, lifted, glowing, wiggling
/// or toppled. `hint` is the hint's count while one points to this piece.
@Composable
internal fun BoardPiece(
  image: String, size: Double, home: CGPoint, board: CGSize, isLifted: Boolean, isTakeable: Boolean, glowReach: Double,
  hint: Int?, isToppled: Boolean, turn: () -> Float, drag: DragTracker?, reducesMotion: Boolean, dark: Boolean,
  modifier: Modifier = Modifier, glide: Animation = BoardTheme.slide, held: CGPoint? = null, glidesWhenLetGo: Boolean = false,
  fadesIn: Boolean = false,
) {
  val density = LocalDensity.current.density
  val place = slidingPlace(
    home = home, board = board, carried = held ?: if (isLifted) drag?.location else null, isLifted = isLifted, glide = glide,
    glidesWhenLetGo = glidesWhenLetGo, reducesMotion = reducesMotion,
  )
  val lift = animated(if (isLifted) BoardTheme.liftedScale.toFloat() else 1f, if (reducesMotion) null else BoardTheme.drop)
  val wobble = Wobble(isOn = isLifted && !reducesMotion)
  val wiggle = HintWiggle(hint = hint, reducesMotion = reducesMotion)
  val topple = Topple(isOn = isToppled, reducesMotion = reducesMotion)
  val side = size
  /// A piece put back on the board fades in; every other is there from the start.
  val appearing = remember { Animatable(if (fadesIn) 0f else 1f) }
  LaunchedEffect(Unit) { appearing.animateTo(1f, BoardTheme.slide.spec()) }
  Box(
    modifier.size(side.dp).graphicsLayer {
      val flight = topple()
      val upright = -turn()
      // The hop is up the screen: in the board's frame, up turned back by the board's turn.
      val rise = -flight.rise * side * density
      val back = upright * PI / 180
      val at = place()
      translationX = ((at.x - side / 2) * density - rise * sin(back)).toFloat()
      translationY = ((at.y - side / 2) * density + rise * cos(back)).toFloat()
      rotationZ = upright + flight.degrees.toFloat() + wobble()
      scaleX = lift.value * flight.scale.toFloat()
      scaleY = scaleX
      alpha = appearing.value
    },
  ) {
    Box(
      Modifier.fillMaxSize().graphicsLayer {
        val pose = wiggle()
        // Larger about its middle, then leaning about its base: as one transform about the base,
        // the growth downward is moved the way it leans.
        val sunk = (pose.scale - 1) * this.size.height / 2
        val lean = pose.degrees * PI / 180
        transformOrigin = TransformOrigin(0.5f, 1f)
        scaleX = pose.scale.toFloat()
        scaleY = scaleX
        rotationZ = pose.degrees.toFloat()
        translationX = (-sunk * sin(lean)).toFloat()
        translationY = (sunk * cos(lean)).toFloat()
        alpha = pose.opacity.toFloat()
      },
    ) {
      // Innermost, so that its coming and going remakes the picture alone.
      if (isTakeable) CaptureGlow(image = image, reach = glowReach, reducesMotion = reducesMotion, color = BoardTheme.capture(dark))
      Image(image, Modifier.fillMaxSize())
    }
  }
}

/// Where a piece is drawn: at `home`, gliding there when its tile changes (`BoardTheme.slide`),
/// under the finger while `carried`, and dropped from the finger or as it is put down
/// (`BoardTheme.drop`). A Learn board's piece (`glidesWhenLetGo`) glides to another tile however
/// it was sent there, and drops only back to its own.
@Composable
private fun slidingPlace(
  home: CGPoint, board: CGSize, carried: CGPoint?, isLifted: Boolean, glide: Animation, glidesWhenLetGo: Boolean, reducesMotion: Boolean,
): () -> CGPoint {
  val place = remember { Animatable(Offset(home.x.toFloat(), home.y.toFloat()), Offset.VectorConverter) }
  /// Where the finger last had it, until it has been let go from there; and what it was last
  /// laid out on. Not state: read only as the piece is placed.
  val memory = remember {
    object {
      var carried: CGPoint? = null
      var home = home
      var board = board
      var lifted = isLifted
    }
  }
  if (carried != null) memory.carried = carried
  LaunchedEffect(home, board, carried == null) {
    if (carried != null) return@LaunchedEffect
    val to = Offset(home.x.toFloat(), home.y.toFloat())
    val let = memory.carried
    if (let != null) {
      place.snapTo(Offset(let.x.toFloat(), let.y.toFloat()))
      memory.carried = null
    }
    val dropped = let != null || memory.lifted != isLifted
    val moved = memory.home != home
    val resized = memory.board != board
    memory.home = home
    memory.board = board
    memory.lifted = isLifted
    val glides = if (glidesWhenLetGo) moved else !dropped
    if (reducesMotion || resized) place.snapTo(to) else place.animateTo(to, (if (glides) glide else BoardTheme.drop).spec())
  }
  return {
    val finger = carried ?: memory.carried
    if (finger != null) finger else CGPoint(x = place.value.x.toDouble(), y = place.value.y.toDouble())
  }
}

/// A picked-up piece trembles, in a game and on a Learn board (`LessonBoard`): how far it is
/// turned at the moment, in degrees.
@Composable
internal fun Wobble(isOn: Boolean): () -> Float {
  val time = keyframeLoop(repeating = isOn, period = 0.2)
  return {
    val seconds = time()
    if (seconds == null) 0f else (wobbleTrack.value(at = seconds) * 180 / PI).toFloat()
  }
}

private val wobbleTrack = KeyframeTrack(0.0) {
  linear(PI / 64, duration = 0.05)
  linear(-PI / 64, duration = 0.1)
  linear(0.0, duration = 0.05)
}

/// How a hinted piece is drawn at the moment.
internal class HintPose(val degrees: Double = 0.0, val scale: Double = 1.0, val opacity: Double = 1.0)

/// The piece a hint points to rises a little and rocks on its base, twice, as if nudged; with
/// less motion it fades and comes back twice instead. Again each time the hint's count changes.
@Composable
internal fun HintWiggle(hint: Int?, reducesMotion: Boolean): () -> HintPose {
  val tracks = remember(reducesMotion) {
    /// How far it leans each way.
    val tilt = if (reducesMotion) 0.0 else 12.0
    val rise = if (reducesMotion) 1.0 else 1.15
    val fade = if (reducesMotion) 0.3 else 1.0
    // The springs have no duration: one given a shorter one than it takes to settle stops where
    // it is, and the piece stayed 2.6° to the left and 3% too large.
    Triple(
      KeyframeTrack(1.0) {
        cubic(rise, duration = 0.12)
        linear(rise, duration = 0.44)
        spring(1.0)
      },
      KeyframeTrack(0.0) {
        linear(0.0, duration = 0.06)
        cubic(tilt, duration = 0.1)
        cubic(-tilt, duration = 0.13)
        cubic(tilt, duration = 0.13)
        cubic(-tilt, duration = 0.13)
        spring(0.0)
      },
      KeyframeTrack(1.0) {
        cubic(fade, duration = 0.2)
        cubic(1.0, duration = 0.2)
        cubic(fade, duration = 0.2)
        cubic(1.0, duration = 0.2)
      },
    )
  }
  val time = keyframeTime(trigger = hint, duration = maxOf(tracks.first.duration, tracks.second.duration, tracks.third.duration))
  val still = remember { HintPose() }
  return {
    val seconds = time()
    // A piece the hint has left is still, though its keyframes run on once more.
    if (hint == null || seconds == null) {
      still
    } else {
      HintPose(degrees = tracks.second.value(at = seconds), scale = tracks.first.value(at = seconds), opacity = tracks.third.value(at = seconds))
    }
  }
}

/// A toppling king at the moment: how far it is turned in all, in degrees clockwise, how high it
/// is, in its own heights, and its scale.
internal class ToppleFlight(val degrees: Double = 0.0, val rise: Double = 0.0, val scale: Double = 1.0)

/// A checkmated king hops a little, turning a quarter of a circle in the air, and lands on its
/// side, fallen to the right, where it stays (Sawyer, December 2026, in place of upside down)
/// (`BoardTheme.toppleWait`, `toppleFlight`). A board that shows a mate from the start, or with
/// less motion, has it on its side at once; one stepped back from the mate has it upright at once.
@Composable
internal fun Topple(isOn: Boolean, reducesMotion: Boolean): () -> ToppleFlight {
  val time = keyframeTime(trigger = isOn, duration = toppleRise.duration)
  return {
    val seconds = time()
    // On its side, or upright again, at once.
    val resting = if (isOn) toppleFallen else 0.0
    if (!isOn || reducesMotion || seconds == null) {
      ToppleFlight(degrees = resting)
    } else {
      ToppleFlight(degrees = resting + toppleTurn.value(at = seconds), rise = toppleRise.value(at = seconds), scale = toppleScale.value(at = seconds))
    }
  }
}

/// How far it turns: clockwise, so it falls to the right.
private const val toppleFallen = 90.0
private const val toppleUp = BoardTheme.toppleFlight * 0.52
private const val toppleDown = BoardTheme.toppleFlight - toppleUp

/// Still to turn before it is on its side.
private val toppleTurn = KeyframeTrack(0.0) {
  move(-toppleFallen)
  linear(-toppleFallen, duration = BoardTheme.toppleWait)
  cubic(0.0, duration = toppleUp + toppleDown)
}
private val toppleRise = KeyframeTrack(0.0) {
  move(0.0)
  linear(0.0, duration = BoardTheme.toppleWait)
  cubic(0.4, duration = toppleUp)
  cubic(0.0, duration = toppleDown)
  // A little bounce as it lands.
  cubic(0.05, duration = 0.08)
  cubic(0.0, duration = 0.08)
}
private val toppleScale = KeyframeTrack(1.0) {
  move(1.0)
  linear(1.0, duration = BoardTheme.toppleWait)
  cubic(1.1, duration = toppleUp)
  cubic(1.0, duration = toppleDown)
}
