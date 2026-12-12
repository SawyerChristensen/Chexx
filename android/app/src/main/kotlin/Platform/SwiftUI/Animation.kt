package com.owlorchard.hexchess

import android.os.Handler
import android.os.Looper
import android.view.Choreographer
import androidx.compose.animation.VectorConverter
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.AnimationVector
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.TwoWayConverter
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.repeatable
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import kotlin.math.PI
import kotlinx.coroutines.delay

/// SwiftUI's `Animation`: how a change gets from where it was to where it's going.
///
///     .spring(duration: 0.8, bounce: 0.2)            Animation.spring(duration = 0.8, bounce = 0.2)
///     .spring(response: 0.4, dampingFraction: 0.7)   Animation.spring(response = 0.4, dampingFraction = 0.7)
///     .easeInOut(duration: 0.5)                      Animation.easeInOut(duration = 0.5)
///     .easeOut(duration: 0.3).delay(0.1)             Animation.easeOut(duration = 0.3).delay(0.1)
///     .linear(duration: 2).repeatForever(autoreverses: false)
///                                                    Animation.linear(duration = 2.0).repeatForever(autoreverses = false)
class Animation private constructor(
  private val curve: Curve,
  /// Seconds before it starts.
  val delay: Double = 0.0,
  private val speed: Double = 1.0,
  private val repeats: Int = 1,
  private val autoreverses: Boolean = false,
) {
  private sealed class Curve {
    class Spring(val stiffness: Double, val dampingRatio: Double, val settles: Double) : Curve()
    class Timed(val duration: Double, val easing: Easing) : Curve()
  }

  fun delay(seconds: Double) = Animation(curve, delay + seconds, speed, repeats, autoreverses)
  fun speed(speed: Double) = Animation(curve, delay, this.speed * speed, repeats, autoreverses)
  fun repeatForever(autoreverses: Boolean = true) = Animation(curve, delay, speed, Int.MAX_VALUE, autoreverses)
  fun repeatCount(count: Int, autoreverses: Boolean = true) = Animation(curve, delay, speed, count, autoreverses)

  /// About how long it runs, in seconds, its delay included: for work that waits on it.
  val duration: Double
    get() = delay + when (curve) {
      is Curve.Spring -> curve.settles
      is Curve.Timed -> curve.duration
    } / speed

  /// Compose's animation for this one, for a value of any kind. The delay isn't in it: `animated`
  /// waits it out, and anything else that takes the spec should too.
  fun <T> spec(): AnimationSpec<T> {
    val once: FiniteAnimationSpec<T> = when (curve) {
      is Curve.Spring -> spring(dampingRatio = curve.dampingRatio.toFloat(), stiffness = (curve.stiffness * speed * speed).toFloat())
      is Curve.Timed -> tween(durationMillis = (curve.duration / speed * 1000).toInt().coerceAtLeast(1), easing = curve.easing)
    }
    val mode = if (autoreverses) RepeatMode.Reverse else RepeatMode.Restart
    return when (repeats) {
      1 -> once
      Int.MAX_VALUE -> infiniteRepeatable(asDuration(once), mode)
      else -> repeatable(repeats, asDuration(once), mode)
    }
  }

  /// A repeat needs to know when each pass ends, which a spring doesn't say: timed at how long it
  /// takes to settle, eased out, which is how one reads.
  private fun <T> asDuration(once: FiniteAnimationSpec<T>): androidx.compose.animation.core.DurationBasedAnimationSpec<T> = when (curve) {
    is Curve.Timed -> tween(durationMillis = (curve.duration / speed * 1000).toInt().coerceAtLeast(1), easing = curve.easing)
    is Curve.Spring -> tween(durationMillis = (curve.settles / speed * 1000).toInt().coerceAtLeast(1), easing = easeOutCurve)
  }

  companion object {
    private val easeInOutCurve = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)
    private val easeInCurve = CubicBezierEasing(0.42f, 0f, 1f, 1f)
    private val easeOutCurve = CubicBezierEasing(0f, 0f, 0.58f, 1f)

    /// What `withAnimation { }` uses when it isn't told: SwiftUI's default spring.
    val default: Animation get() = spring(response = 0.55, dampingFraction = 1.0)

    /// A spring that takes about `duration` to get there, overshooting by `bounce` (0 for none).
    fun spring(duration: Double = 0.5, bounce: Double = 0.0): Animation =
      spring(response = duration, dampingFraction = if (bounce >= 0) 1 - bounce else 1 / (1 + bounce))

    fun spring(response: Double, dampingFraction: Double, @Suppress("UNUSED_PARAMETER") blendDuration: Double = 0.0): Animation {
      val period = response.coerceAtLeast(0.01)
      val stiffness = (2 * PI / period) * (2 * PI / period)
      return Animation(Curve.Spring(stiffness, dampingFraction.coerceAtLeast(0.05), settles = period * (if (dampingFraction < 1) 1.6 else 1.2)))
    }

    /// A spring by its physics, the mass one.
    fun interpolatingSpring(stiffness: Double, damping: Double): Animation {
      val ratio = damping / (2 * kotlin.math.sqrt(stiffness))
      return Animation(Curve.Spring(stiffness, ratio.coerceAtLeast(0.05), settles = 2 * PI / kotlin.math.sqrt(stiffness) * 1.6))
    }

    val smooth: Animation get() = spring(duration = 0.5, bounce = 0.0)
    val snappy: Animation get() = spring(duration = 0.5, bounce = 0.15)
    val bouncy: Animation get() = spring(duration = 0.5, bounce = 0.3)
    fun smooth(duration: Double = 0.5, extraBounce: Double = 0.0) = spring(duration = duration, bounce = extraBounce)
    fun snappy(duration: Double = 0.5, extraBounce: Double = 0.0) = spring(duration = duration, bounce = 0.15 + extraBounce)
    fun bouncy(duration: Double = 0.5, extraBounce: Double = 0.0) = spring(duration = duration, bounce = 0.3 + extraBounce)

    val easeInOut: Animation get() = easeInOut(duration = 0.35)
    val easeIn: Animation get() = easeIn(duration = 0.35)
    val easeOut: Animation get() = easeOut(duration = 0.35)
    val linear: Animation get() = linear(duration = 0.35)
    fun easeInOut(duration: Double) = Animation(Curve.Timed(duration, easeInOutCurve))
    fun easeIn(duration: Double) = Animation(Curve.Timed(duration, easeInCurve))
    fun easeOut(duration: Double) = Animation(Curve.Timed(duration, easeOutCurve))
    fun linear(duration: Double) = Animation(Curve.Timed(duration, LinearEasing))
    fun timingCurve(c0x: Double, c0y: Double, c1x: Double, c1y: Double, duration: Double = 0.35) =
      Animation(Curve.Timed(duration, CubicBezierEasing(c0x.toFloat(), c0y.toFloat(), c1x.toFloat(), c1y.toFloat())))
  }
}

/// What `withAnimation` has asked for, for the changes it wraps to be drawn with. SwiftUI carries
/// this with the change itself; Compose has nothing of the kind, so it's kept here for the frame
/// the change is composed in, where `animated` picks it up.
object Transaction {
  internal var animation: Animation? = null
    private set
  private var generation = 0
  private val main = Handler(Looper.getMainLooper())

  internal fun begin(animation: Animation?) {
    this.animation = animation
    val mine = ++generation
    // Kept through the frame that composes the change and let go after it: two frames on.
    main.post {
      Choreographer.getInstance().postFrameCallback {
        Choreographer.getInstance().postFrameCallback {
          if (generation == mine) this.animation = null
        }
      }
    }
  }
}

/// SwiftUI's `withAnimation`: whatever `body` changes, every `animated` value that follows from it
/// moves to its new place by `animation` instead of jumping. `completion`, where there is one, runs
/// when the animation has had its time. Call it on the main thread, as on iOS.
///
///     withAnimation(.spring(duration: 0.8, bounce: 0.2)) { desk = .host }
///     withAnimation(Animation.spring(duration = 0.8, bounce = 0.2)) { desk = TableDesk.host }
fun withAnimation(animation: Animation? = Animation.default, completion: (() -> Unit)? = null, body: () -> Unit) {
  Transaction.begin(animation)
  body()
  if (completion != null) {
    Handler(Looper.getMainLooper()).postDelayed({ completion() }, ((animation?.duration ?: 0.0) * 1000).toLong())
  }
}

/// What `animated` keeps, and the state it hands out: one for good, reading whichever animatable it
/// follows now — a jump starts a new one — so a caller that keeps the state (in a `remember`, as
/// `CardFan`'s layout does) follows the jumps as well as the travels.
private class Animated<T, V : AnimationVector>(animatable: Animatable<T, V>) : State<T> {
  var animatable by mutableStateOf(animatable)
  override val value: T get() = animatable.value
}

/// A value that moves the way SwiftUI's animated properties do. It follows `target`: jumping to it,
/// unless the change came inside `withAnimation` — or `animation` is given, which is the Swift's
/// `.animation(_:value:)` on the view — and then it travels there.
///
///     .offset(y: lifted ? -20 : 0)          Modifier.offset { IntOffset(0, lift.value.dp.roundToPx()) }
///                                           where  val lift = animated(if (lifted) -20.0 else 0.0)
///
/// Read `.value` where it's used — in a `graphicsLayer` or `offset` block, or a `Canvas` — and the
/// frames of the animation redo only that.
@Composable
fun <T, V : AnimationVector> animated(target: T, converter: TwoWayConverter<T, V>, animation: Animation? = null): State<T> {
  val holder = remember { Animated(Animatable(target, converter)) }
  // Which animatable is followed is read unobserved here: a jump changes it in this very pass, and
  // only what reads the value has anything to redo for that.
  val changed = Snapshot.withoutReadObservation { holder.animatable }.targetValue != target
  val moving = if (changed) animation ?: Transaction.animation else null
  if (changed && moving == null) {
    // No animation asked for: there at once, in this very frame.
    holder.animatable = Animatable(target, converter)
  }
  val animatable = Snapshot.withoutReadObservation { holder.animatable }
  LaunchedEffect(target) {
    if (moving != null && animatable.targetValue != target) {
      if (moving.delay > 0) delay((moving.delay * 1000).toLong())
      animatable.animateTo(target, moving.spec())
    }
  }
  return holder
}

@Composable
fun animated(target: Float, animation: Animation? = null): State<Float> = animated(target, Float.VectorConverter, animation)

private val doubleConverter = TwoWayConverter<Double, AnimationVector1D>({ AnimationVector1D(it.toFloat()) }, { it.value.toDouble() })

@Composable
fun animated(target: Double, animation: Animation? = null): State<Double> = animated(target, doubleConverter, animation)

@Composable
fun animated(target: Dp, animation: Animation? = null): State<Dp> = animated(target, Dp.VectorConverter, animation)

@Composable
fun animated(target: Offset, animation: Animation? = null): State<Offset> = animated(target, Offset.VectorConverter, animation)

@Composable
fun animated(target: Color, animation: Animation? = null): State<Color> =
  animated(target, remember(target.colorSpace) { Color.VectorConverter(target.colorSpace) }, animation)

/// A flag as a number that travels between 0 and 1: for an opacity, or anything worked out from
/// how far along a change is.
@Composable
fun animated(target: Boolean, animation: Animation? = null): State<Float> = animated(if (target) 1f else 0f, animation)

/// A jump, as an `AnimationSpec`: for a Compose API that wants one where the Swift animates nothing.
fun <T> noAnimation(): AnimationSpec<T> = snap()
