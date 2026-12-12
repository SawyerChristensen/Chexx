package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import kotlin.math.PI
import kotlin.math.exp

// ANDROID: SwiftUI's `keyframeAnimator` and its tracks, as much of them as the board's pieces use
// (`Wobble`, `HintWiggle`, `Topple` in BoardPieces.kt). No Swift file of this name.

/// One value's path through time: SwiftUI's `KeyframeTrack`.
///
///     KeyframeTrack(\.rise) {                         KeyframeTrack(0.0) {
///         MoveKeyframe(0)                                 move(0.0)
///         LinearKeyframe(0, duration: wait)               linear(0.0, duration = wait)
///         CubicKeyframe(0.4, duration: up)                cubic(0.4, duration = up)
///         SpringKeyframe(0)                               spring(0.0)
///     }                                               }
///
/// A cubic keyframe's speed where it meets another is the slope between its two neighbours, as
/// SwiftUI's is (a Catmull-Rom curve); where it meets a straight line or the track's end it is
/// still. A spring keyframe is SwiftUI's default spring, which has no bounce.
internal class KeyframeTrack(private val initial: Double, build: KeyframeTrack.() -> Unit) {
  private enum class Kind { move, linear, cubic, spring }
  private class Keyframe(val kind: Kind, val value: Double, val duration: Double)

  private val keyframes = ArrayList<Keyframe>()

  fun move(value: Double) { keyframes.add(Keyframe(Kind.move, value, 0.0)) }
  fun linear(value: Double, duration: Double) { keyframes.add(Keyframe(Kind.linear, value, duration)) }
  fun cubic(value: Double, duration: Double) { keyframes.add(Keyframe(Kind.cubic, value, duration)) }
  fun spring(value: Double) { keyframes.add(Keyframe(Kind.spring, value, springSettles)) }

  init {
    build()
  }

  /// How long the track runs.
  val duration: Double get() = keyframes.sumOf { it.duration }

  /// The value `time` seconds in; after the end, the last keyframe's.
  fun value(at: Double): Double {
    var start = 0.0
    var from = initial
    for ((index, keyframe) in keyframes.withIndex()) {
      val end = start + keyframe.duration
      if (keyframe.kind != Kind.move && at < end) {
        val t = ((at - start) / keyframe.duration).coerceIn(0.0, 1.0)
        return when (keyframe.kind) {
          Kind.linear, Kind.move -> from + (keyframe.value - from) * t
          Kind.cubic -> {
            val leaving = speed(at = index - 1) * keyframe.duration
            val arriving = speed(at = index) * keyframe.duration
            val t2 = t * t
            val t3 = t2 * t
            (2 * t3 - 3 * t2 + 1) * from + (t3 - 2 * t2 + t) * leaving + (-2 * t3 + 3 * t2) * keyframe.value + (t3 - t2) * arriving
          }
          Kind.spring -> {
            // Critically damped, from rest or from the speed it arrived with.
            val omega = 2 * PI / 0.5
            val away = from - keyframe.value
            val seconds = at - start
            keyframe.value + (away + (speed(at = index - 1) + omega * away) * seconds) * exp(-omega * seconds)
          }
        }
      }
      start = end
      from = keyframe.value
    }
    return from
  }

  /// The value's speed as keyframe `index` is reached (-1: the start), in units a second.
  private fun speed(at: Int): Double {
    val index = at
    if (index < 0 || index >= keyframes.size - 1) return 0.0
    val here = keyframes[index]
    val next = keyframes[index + 1]
    if (here.kind != Kind.cubic || next.kind != Kind.cubic) return 0.0
    val before = if (index == 0) initial else keyframes[index - 1].value
    val span = here.duration + next.duration
    return if (span > 0) (next.value - before) / span else 0.0
  }

  private companion object {
    /// How long SwiftUI's default spring takes to come to rest, near enough.
    const val springSettles = 0.9
  }
}

/// SwiftUI's `keyframeAnimator(initialValue:trigger:)`: the seconds since `trigger` last changed,
/// for `duration` seconds after each change, and nil before the first change and once the
/// keyframes have run out, when whatever they move is at rest.
///
/// Read what it hands back where a thing is drawn (a `graphicsLayer` block), so that a frame
/// redraws the piece and nothing more.
@Composable
internal fun <T> keyframeTime(trigger: T, duration: Double): () -> Double? {
  /// The trigger the keyframes last ran to their end for; at first, the one this began with.
  val settled = remember { mutableStateOf(trigger) }
  val clock = remember { mutableStateOf<Pair<T, Double>?>(null) }
  LaunchedEffect(trigger) {
    if (settled.value == trigger) return@LaunchedEffect
    val start = withFrameNanos { it }
    var seconds = 0.0
    while (seconds < duration) {
      seconds = withFrameNanos { (it - start) / 1e9 }
      clock.value = trigger to seconds
    }
    settled.value = trigger
  }
  return {
    // Until the first frame after a change, the keyframes are at their start.
    if (settled.value == trigger) null else clock.value?.takeIf { it.first == trigger }?.second ?: 0.0
  }
}

/// SwiftUI's `keyframeAnimator(initialValue:repeating:)`: the seconds into a loop `period` long,
/// while `repeating`; nil while not.
@Composable
internal fun keyframeLoop(repeating: Boolean, period: Double): () -> Double? {
  val clock = remember { mutableStateOf<Double?>(null) }
  LaunchedEffect(repeating) {
    if (!repeating) {
      clock.value = null
      return@LaunchedEffect
    }
    val start = withFrameNanos { it }
    while (true) {
      clock.value = withFrameNanos { ((it - start) / 1e9) % period }
    }
  }
  return { if (repeating) clock.value ?: 0.0 else null }
}
