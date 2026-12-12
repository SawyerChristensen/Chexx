package com.owlorchard.hexchess

import kotlin.math.abs
import org.junit.Assert.assertTrue
import org.junit.Test

/// The paths a wiggling and a toppling piece follow (`KeyframeTrack`, which stands in for
/// SwiftUI's keyframes; there is no Swift test of this name).
class BoardKeyframesTests {
  private fun near(a: Double, b: Double, within: Double = 0.001) = abs(a - b) < within

  @Test fun aTrackIsAtEachKeyframeWhenItsTimeComes() {
    val track = KeyframeTrack(0.0) {
      move(-90.0)
      linear(-90.0, duration = 0.3)
      cubic(0.0, duration = 0.5)
    }
    assertTrue(near(track.duration, 0.8))
    assertTrue(near(track.value(at = 0.0), -90.0))
    assertTrue(near(track.value(at = 0.29), -90.0))
    assertTrue(near(track.value(at = 0.55), -45.0), "half way through an even turn")
    assertTrue(near(track.value(at = 0.8), 0.0))
    assertTrue(near(track.value(at = 5.0), 0.0), "and stays at its last")
  }

  private fun assertTrue(condition: Boolean, message: String) = assertTrue(message, condition)

  /// A hop goes up, comes down, and bounces a little: never far under the ground.
  @Test fun aHopComesBackDown() {
    val rise = KeyframeTrack(0.0) {
      move(0.0)
      linear(0.0, duration = 0.3)
      cubic(0.4, duration = 0.26)
      cubic(0.0, duration = 0.24)
      cubic(0.05, duration = 0.08)
      cubic(0.0, duration = 0.08)
    }
    assertTrue(near(rise.value(at = 0.56), 0.4))
    assertTrue(near(rise.value(at = 0.8), 0.0))
    assertTrue(near(rise.value(at = 0.88), 0.05))
    var time = 0.0
    while (time < 1.0) {
      val value = rise.value(at = time)
      assertTrue(value > -0.02 && value < 0.42, "at $time: $value")
      time += 0.005
    }
  }

  /// A spring comes to rest where it is going, with no bounce past it.
  @Test fun aSpringSettles() {
    val lean = KeyframeTrack(0.0) {
      cubic(-12.0, duration = 0.13)
      spring(0.0)
    }
    assertTrue(near(lean.value(at = 0.13), -12.0))
    var time = 0.13
    while (time < lean.duration) {
      val value = lean.value(at = time)
      assertTrue(value <= 0.001 && value >= -12.001, "at $time: $value")
      time += 0.01
    }
    assertTrue(abs(lean.value(at = lean.duration - 0.001)) < 0.05, "at rest by its end")
  }
}
