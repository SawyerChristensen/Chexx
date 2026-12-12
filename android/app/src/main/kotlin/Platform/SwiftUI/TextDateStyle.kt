package com.owlorchard.hexchess

import android.icu.text.DateFormat
import android.icu.text.MeasureFormat
import android.icu.util.Measure
import android.icu.util.MeasureUnit
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import java.util.Date
import kotlin.math.abs
import kotlin.math.floor

/// A date written into a line of words the way SwiftUI's `Text` writes one: `Text(date, style:)`
/// and `Text(date, format:)`, as far as the app uses them. A date is seconds since 1970.
///
///     Text("Ends in \(endsAt, style: .relative)")     L("Ends in %@", TextDateStyle.relative(endsAt))
///     Text("More at \(resetAt, style: .time)")        L("More at %@", TextDateStyle.time(resetAt))
///     Text("Renews \(ends, format: .dateTime.month(.abbreviated).day())")
///                                                     L("Renews %@", TextDateStyle.monthDay(ends))
object TextDateStyle {
  /// `.relative`: how far off `date` is from `now`, before it or after, as its two biggest units
  /// that aren't nothing — "5 hr, 23 min", "23 min, 4 sec", "4 sec" — in the phone's language.
  /// Counted down in whole seconds, as SwiftUI's is: 59 seconds is "59 sec" until it's 58.
  fun relative(date: Double, now: Double): String {
    var seconds = floor(abs(date - now)).toLong()
    val days = seconds / 86_400
    seconds -= days * 86_400
    val hours = seconds / 3_600
    seconds -= hours * 3_600
    val minutes = seconds / 60
    seconds -= minutes * 60
    val parts: List<Measure> = when {
      days > 0 -> listOfNotNull(Measure(days, MeasureUnit.DAY), if (hours > 0) Measure(hours, MeasureUnit.HOUR) else null)
      hours > 0 -> listOfNotNull(Measure(hours, MeasureUnit.HOUR), if (minutes > 0) Measure(minutes, MeasureUnit.MINUTE) else null)
      minutes > 0 -> listOfNotNull(Measure(minutes, MeasureUnit.MINUTE), if (seconds > 0) Measure(seconds, MeasureUnit.SECOND) else null)
      else -> listOf(Measure(seconds, MeasureUnit.SECOND))
    }
    return MeasureFormat.getInstance(AppleStrings.locale, MeasureFormat.FormatWidth.SHORT).formatMeasures(*parts.toTypedArray())
  }

  /// `.time`: the time of day, to the minute, as the phone writes one — "3:28 AM", "03:28".
  fun time(date: Double): String {
    val moment = Date((date * 1000).toLong())
    // The phone's own choice of a twelve- or twenty-four-hour clock, where it can be asked.
    val formatted = try {
      if (Platform.isInstalled) android.text.format.DateFormat.getTimeFormat(Platform.context).format(moment) else null
    } catch (_: Exception) {
      null
    }
    return formatted ?: DateFormat.getTimeInstance(DateFormat.SHORT, AppleStrings.locale).format(moment)
  }

  /// `.dateTime.month(.abbreviated).day()`: "Dec 17", "17. Dez.".
  fun monthDay(date: Double): String =
    DateFormat.getInstanceForSkeleton("MMMd", AppleStrings.locale).format(Date((date * 1000).toLong()))

  /// `relative` against a clock of its own, which composes whatever reads it again each second:
  /// `Text(date, style: .relative)` counts down by itself, whatever else is going on round it.
  /// Call it from the smallest composable that shows the line.
  @Composable
  fun relative(date: Double): String {
    val now by rememberPeriodicTimeline(by = 1.0)
    return relative(date, now = now)
  }
}
