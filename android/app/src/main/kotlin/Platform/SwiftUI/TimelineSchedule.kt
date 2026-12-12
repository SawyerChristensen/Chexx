package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import kotlin.math.floor
import kotlinx.coroutines.delay

// SwiftUI's `TimelineView` on a schedule that isn't every frame (that one is `rememberTimeline`, in
// Canvas.kt): a time, in seconds since 1970, that moves on when the schedule says, and composes
// whatever reads it again when it does.
//
//     TimelineView(.periodic(from: .now, by: 6)) { timeline in … timeline.date … }
//     val date by rememberPeriodicTimeline(by = 6.0)
//
//     TimelineView(.everyMinute) { … }                   val date by rememberEveryMinuteTimeline()
//     TimelineView(.explicit(dates)) { … }               val date by rememberExplicitTimeline(dates)
//
// Each waits out the time to its next date rather than counting frames, so nothing is drawn in
// between.

private fun timelineNow(): Double = System.currentTimeMillis() / 1000.0

/// `.periodic(from: .now, by: interval)`: now, and every `by` seconds after.
@Composable
fun rememberPeriodicTimeline(by: Double): State<Double> {
  val date = remember { mutableDoubleStateOf(timelineNow()) }
  LaunchedEffect(by) {
    val start = date.doubleValue
    var beat = 0L
    while (true) {
      beat += 1
      val next = start + beat * by
      val wait = next - timelineNow()
      if (wait > 0) delay((wait * 1000).toLong())
      // Away long enough to have missed some: on to the latest of them.
      beat = maxOf(beat, floor((timelineNow() - start) / by).toLong())
      date.doubleValue = start + beat * by
    }
  }
  return date
}

/// `.everyMinute`: the start of this minute, and of every one after.
@Composable
fun rememberEveryMinuteTimeline(): State<Double> {
  val date = remember { mutableDoubleStateOf(floor(timelineNow() / 60) * 60) }
  LaunchedEffect(Unit) {
    while (true) {
      val next = (floor(timelineNow() / 60) + 1) * 60
      delay(((next - timelineNow()) * 1000).toLong().coerceAtLeast(1))
      date.doubleValue = floor(timelineNow() / 60) * 60
    }
  }
  return date
}

/// `.explicit(dates)`: each of `dates` as it comes round, in order.
///
/// As SwiftUI's does, it starts on the latest date that has already come — and where none has, on
/// the first of them, as though it had: a list whose dates are all still ahead draws its first
/// frame for a moment that hasn't arrived. Start the list with now where that matters.
///
/// Pass a list that stays the same from one composition to the next (`remember` it): a new list
/// starts the schedule again.
@Composable
fun rememberExplicitTimeline(dates: List<Double>): State<Double> {
  val date = remember(dates) {
    val now = timelineNow()
    mutableDoubleStateOf(dates.lastOrNull { it <= now } ?: dates.firstOrNull() ?: now)
  }
  LaunchedEffect(dates) {
    for (next in dates) {
      if (next <= date.doubleValue) continue
      val wait = next - timelineNow()
      if (wait > 0) delay((wait * 1000).toLong())
      date.doubleValue = next
    }
  }
  return date
}
