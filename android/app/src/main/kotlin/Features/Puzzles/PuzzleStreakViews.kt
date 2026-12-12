package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/// The flame at the top of the Puzzles tab, with the days in a row solved. The flame is always
/// orange; the badge around it glows once today's puzzle is solved, and is grey while it is
/// still to do and the streak is waiting on it.
///
/// `isLarge`: the flame as the top bar draws its items' symbols (the Swift's `imageScale(.large)`,
/// which `TopCornerStreak` asks for).
@Composable
fun StreakBadge(
  count: Int,
  isLit: Boolean,
  /// Drawn clear, where the badge is drawn over the tabs in its place (`TopCorner`): kept for
  /// TalkBack and to say where it is.
  isClear: Boolean = false,
  isLarge: Boolean = false,
  modifier: Modifier = Modifier,
) {
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val dark = isSystemInDarkTheme()
  // The flame hops as the count changes, as the iPhone's symbol bounces.
  val hop = remember { Animatable(1f) }
  var shown by remember { mutableStateOf(count) }
  LaunchedEffect(count) {
    if (count == shown) return@LaunchedEffect
    shown = count
    if (lowMotionEnabled) return@LaunchedEffect
    hop.animateTo(1.25f, tween(120))
    hop.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = 380f))
  }

  Row(
    modifier = modifier
      .testTag(A11y.Puzzle.streak)
      .clearAndSetSemantics { contentDescription = L("Puzzle streak: %lld", count) }
      .height(StreakBadge.height.dp)
      .background(if (isClear) Color.Transparent else StreakBadge.tint(isLit = isLit), CircleShape)
      // The capsule follows the count as it gains a digit.
      .then(if (lowMotionEnabled) Modifier else Modifier.animateContentSize(spring(dampingRatio = 0.85f, stiffness = 500f)))
      .padding(horizontal = StreakBadge.sidePadding.dp),
    horizontalArrangement = Arrangement.spacedBy(StreakBadge.spacing.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Flame(
      size = StreakBadge.fontSize, isLarge = isLarge,
      color = if (isClear) Color.Transparent else StreakBadge.flameColor(dark),
      modifier = Modifier.graphicsLayer {
        scaleX = hop.value
        scaleY = hop.value
      },
    )
    StreakBadge.number(count = count, color = if (isClear) Color.Transparent else SystemColors.label(dark), lowMotion = lowMotionEnabled)
  }
}

object StreakBadge {
  const val symbol = "flame.fill"

  /// The iPhone's orange, in light mode; `flameColor(dark)` is the one to draw with.
  val flameColor = SystemColors.orange(dark = false)
  fun flameColor(dark: Boolean): Color = SystemColors.orange(dark)

  /// The count's words, and the size the flame is drawn for: the serif, bold, at 20.
  const val fontSize = 20.0
  val font = TextStyle(fontFamily = FontFamily.Serif, fontWeight = FontWeight.Bold, fontSize = fontSize.sp)
  const val spacing = 7.0

  /// Room either side of the flame and the number, so the capsule does not hug them.
  const val sidePadding = 20.0
  const val height = 42.0

  /// The capsule's colour: glowing once today's puzzle is solved, grey before.
  @Composable
  fun tint(isLit: Boolean): Color {
    val dark = isSystemInDarkTheme()
    return if (isLit) flameColor(dark).opacity(0.15) else SystemColors.secondaryLabel(dark).opacity(0.12)
  }

  /// The days in a row, each new count rolling in over the last.
  @Composable
  fun number(count: Int, color: Color = SystemColors.label(isSystemInDarkTheme()), lowMotion: Boolean = false) {
    val words: @Composable (Int) -> Unit = { shown ->
      PhoneWords(
        text = L("%lld", shown), type = PhoneType.system(fontSize), color = color, weight = FontWeight.Bold,
        lineLimit = 1, monospacedDigit = true,
      )
    }
    if (lowMotion) {
      words(count)
    } else {
      AnimatedContent(
        targetState = count,
        transitionSpec = {
          val up = if (targetState > initialState) 1 else -1
          (slideInVertically { it * up / 2 } + fadeIn()) togetherWith (slideOutVertically { -it * up / 2 } + fadeOut())
        },
        label = "streak",
      ) { shown -> words(shown) }
    }
  }
}

/// The streak's flame, for a font of `size`: Material's, about as tall beside the count as the
/// iPhone's stands at that size, bold, in the room it takes in a row.
// ANDROID: SF Symbols are Apple's; this is Google's own flame (`Symbols.vector`).
@Composable
private fun Flame(size: Double, isLarge: Boolean, color: Color, modifier: Modifier = Modifier) {
  // A bold flame stands 1.085 of the font's size tall, and at the large scale 1.4.
  val tall = size * (if (isLarge) 1.4 else 1.085)
  val wide = Inked.extent(StreakBadge.symbol, tall).width
  // An icon's frame is a little wider than what is drawn in it.
  Box(modifier.size(width = (wide * 1.18).dp, height = tall.dp), contentAlignment = Alignment.Center) {
    InkedSymbol(StreakBadge.symbol, reach = tall, color = color)
  }
}

/// The streak at the top bar's start on the Puzzles tab, where the trophy and the contents are on
/// the Play and Learn tabs (`TopCornerItem`).
@Composable
fun TopCornerStreak(count: Int, isLit: Boolean) {
  TopCornerItem(
    tab = HomeTab.puzzles, symbol = StreakBadge.symbol,
    // So the capsule and the count grow out of the icon as the tab is come to (`TopCornerOverlay`).
    streak = TopCorner.Streak(count = count, isLit = isLit), isButtonLabel = false,
  ) { isClear ->
    // The flame as the bar draws its items' symbols.
    StreakBadge(count = count, isLit = isLit, isClear = isClear, isLarge = true)
  }
}

/// Under the board once the day's puzzle is done: the streak it made, when the next puzzle comes,
/// and, until the player has them, an offer of a reminder each morning.
@Composable
fun PuzzleFinishedNote(
  isSolved: Boolean,
  /// Days in a row, today's included.
  streak: Int,
  modifier: Modifier = Modifier,
) {
  var reminderEnabled by rememberSetting(SettingsKey.dailyPuzzleReminderEnabled, default = false)
  /// The player said no to notifications, here or in the system's Settings: no use offering.
  var notificationsDenied by remember { mutableStateOf(false) }

  // The headline and, under it, when the next puzzle comes: no more, since the status over it has
  // already said how the puzzle went.
  Column(
    // A little more room under the status ("Checkmate!") than the board's footer leaves.
    modifier = modifier.padding(top = 4.dp),
    verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    Headline(isSolved = isSolved, streak = streak)
    // Where nothing can post a reminder (`PuzzleReminders.poster`: a preview, a test) none is
    // offered: the countdown stands in its place, as where notifications were refused.
    if (reminderEnabled || notificationsDenied || PuzzleReminders.poster == null) {
      Countdown()
    } else {
      RemindMe(
        // Asks for the system's permission first; refused, the offer goes and the countdown shows.
        onPress = {
          NotificationManager.requestAuthorization { granted ->
            if (!granted) {
              notificationsDenied = true
              return@requestAuthorization
            }
            reminderEnabled = true
            Platform.scope.launch { PuzzleReminders.refresh() }
          }
        },
      )
    }
  }
  LaunchedEffect(Unit) {
    if (PuzzleReminders.poster == null) return@LaunchedEffect
    NotificationManager.authorizationStatus { status ->
      notificationsDenied = status == UNAuthorizationStatus.denied
    }
  }
}

@Composable
private fun Headline(isSolved: Boolean, streak: Int) {
  val dark = isSystemInDarkTheme()
  val words: @Composable (String) -> Unit = {
    PhoneWords(
      text = it, type = PhoneType.title3, color = SystemColors.label(dark), weight = FontWeight.SemiBold,
      lineLimit = 2, minimumScaleFactor = 0.8,
    )
  }
  if (!isSolved) {
    words(L("Come back tomorrow for a new puzzle!"))
  } else if (streak >= 2) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
      Flame(size = PhoneType.title3.size, isLarge = false, color = StreakBadge.flameColor(dark))
      words(L("%lld-day streak!", streak))
    }
  } else {
    words(L("Your streak starts today!"))
  }
}

/// Counts down to midnight, when the next puzzle is set.
@Composable
private fun Countdown() {
  val left by produceState(initialValue = PuzzleCountdown.secondsLeft()) {
    while (true) {
      delay(1000 - System.currentTimeMillis() % 1000)
      value = PuzzleCountdown.secondsLeft()
    }
  }
  PhoneWords(
    text = L("New puzzle in %@", PuzzleCountdown.text(left)), type = PhoneType.callout,
    color = SystemColors.secondaryLabel(isSystemInDarkTheme()), lineLimit = 2, minimumScaleFactor = 0.8,
    monospacedDigit = true,
  )
}

/// A timer's words, as the iPhone's `Text(timerInterval:countsDown:)` writes them.
internal object PuzzleCountdown {
  /// Whole seconds until the next puzzle, never less than none.
  fun secondsLeft(now: Double = System.currentTimeMillis() / 1000.0): Long =
    maxOf(0L, Math.ceil(PuzzleSession.nextPuzzleTime(after = now) - now).toLong())

  /// "5:04:09" with hours to go, "4:09" within the hour.
  fun text(seconds: Long): String {
    val hours = seconds / 3600
    val minutes = seconds % 3600 / 60
    val rest = seconds % 60
    return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, rest) else "%d:%02d".format(minutes, rest)
  }
}

/// The offer of a reminder: a bell and the words in the accent's words, in the hexagon-ended
/// outline, a size smaller than the help buttons it stands in the place of.
@Composable
internal fun RemindMe(onPress: () -> Unit) {
  val dark = isSystemInDarkTheme()
  val theme = LocalAppTheme.current
  val words = theme.words(dark = dark)
  val accent = theme.accent
  Row(
    modifier = Modifier
      .testTag(A11y.Puzzle.remindMe)
      .plainButton(action = onPress)
      .height(36.dp)
      .drawBehind {
        val outline = HexagonEdgeRectangleShape().createOutline(size, layoutDirection, this)
        drawOutline(outline, accent, style = Stroke(width = 1.5.dp.toPx()))
      }
      .padding(horizontal = 22.dp),
    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
  ) {
    // The iPhone's `bell.fill`, at the words' size.
    Image(
      imageVector = Icons.Rounded.Notifications, contentDescription = null,
      modifier = Modifier.size((PhoneType.callout.size * 1.2).dp), colorFilter = ColorFilter.tint(words),
    )
    PhoneWords(
      text = L("Remind me when it's ready"), type = PhoneType.callout, color = words, weight = FontWeight.SemiBold,
      lineLimit = 1, minimumScaleFactor = 0.8,
    )
  }
}
