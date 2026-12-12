package com.owlorchard.hexchess

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/// The settings as the gear shows them: a card in the middle of the screen over the dimmed menu,
/// closed by its ×, a tap outside it or the system's back. On a partly folded phone, in the
/// middle of the half after the fold, the right or (held like a laptop) the bottom, where the Play
/// tab has its buttons, so that no row is on the fold. Where the card is too tall for its place,
/// its rows close up (`SettingsView.isCompact`), and should that not do, it scrolls. Folding and
/// unfolding with it open, it glides from one place to the other.
///
/// The home screen draws it over everything it shows, the tab bar too (`LocalSettingsPopup`), so
/// that the card can fade and settle into place by itself.
///
/// `dimsScreen`: false where something else has dimmed the screen already (a dialog's window).
// ANDROID: the Swift keeps this in SettingsView.swift, and presents it as a full-screen cover
// with a clear background. Here it is one of the home screen's own views, over the rest.
@Composable
fun SettingsPopup(isPresented: MutableState<Boolean>, modifier: Modifier = Modifier, dimsScreen: Boolean = true) {
  var isShown by remember { mutableStateOf(false) }
  /// A change of where the card goes is the device folding, not the card opening.
  var glidesOnFolding by remember { mutableStateOf(false) }
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val isStill = lowMotionEnabled || LocalReduceMotion.current || remember { MotionSettings.isReduceMotionEnabled }

  val shown by animateFloatAsState(
    targetValue = if (isShown) 1f else 0f,
    animationSpec = if (isStill) snap<Float>() else Animation.snappy(duration = if (isShown) 0.25 else 0.2).spec<Float>(),
    finishedListener = { if (it == 0f && !isShown) isPresented.value = false },
    label = "settings",
  )
  fun close() {
    isShown = false
  }
  LaunchedEffect(Unit) {
    // The card has found its size by the second frame (`FirstThatFits`).
    repeat(2) { withFrameNanos { } }
    isShown = true
    delay(300)
    glidesOnFolding = true
  }
  SystemBack(enabled = isShown) { close() }

  // Where the card goes: the whole screen, or on a partly folded one the half after the fold. The
  // band of the fold keeps clear of it, margins included.
  val shape = LocalWindowShape.current
  val band = shape.foldBand
  val glide = if (glidesOnFolding && !isStill) Animation.smooth.spec<Dp>() else snap<Dp>()
  val before by animateDpAsState(if (band != null && shape.foldSplitsSideBySide) band.right.dp else 0.dp, glide, label = "fold, across")
  val above by animateDpAsState(if (band != null && shape.foldSplitsTopAndBottom) band.bottom.dp else 0.dp, glide, label = "fold, down")
  // The half after the fold starts at the fold, not at the screen's own edge there.
  val safe = WindowInsets.safeDrawing
  val edges = when {
    band != null && shape.foldSplitsSideBySide -> safe.only(WindowInsetsSides.Vertical + WindowInsetsSides.Right)
    band != null && shape.foldSplitsTopAndBottom -> safe.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom)
    else -> safe
  }
  val title = L("Settings")

  Box(modifier.fillMaxSize().semantics { paneTitle = title }) {
    if (dimsScreen) Box(Modifier.fillMaxSize().graphicsLayer { alpha = shown.coerceIn(0f, 1f) }.background(Color.Black.copy(alpha = 0.3f)))
    // A tap outside the card reaches the dimmed screen behind.
    Box(
      Modifier
        .fillMaxSize()
        .clearAndSetSemantics { }
        .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { close() },
    )
    Box(Modifier.fillMaxSize().absolutePadding(left = before, top = above).windowInsetsPadding(edges)) {
      FirstThatFits(
        modifier = Modifier.graphicsLayer {
          alpha = shown.coerceIn(0f, 1f)
          scaleX = 0.94f + 0.06f * shown
          scaleY = 0.94f + 0.06f * shown
        },
      ) { isCompact -> SettingsCard(isCompact = isCompact, close = ::close) }
    }
  }
}

/// The settings' pop-up, where the home screen shows it: true while it is up. Nil outside the home
/// screen, where a top bar shows its own.
val LocalSettingsPopup = staticCompositionLocalOf<MutableState<Boolean>?> { null }

/// The card in the middle of its room: as it is if it fits, closed up if that fits, and closed up
/// in a scroll view if nothing does. The Swift's `ViewThatFits(in: .vertical)`.
// ANDROID: one card is ever built, so that each row is in the window once: it is tried as it is,
// and built again closed up only once it has been found too tall. That takes a frame, which the
// pop-up waits out before it shows (`SettingsPopup`).
@Composable
private fun FirstThatFits(modifier: Modifier = Modifier, card: @Composable (isCompact: Boolean) -> Unit) {
  BoxWithConstraints(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    val room = constraints.maxHeight
    val density = LocalDensity.current
    // How tall each was found to be at this width; unknown, it is tried.
    var regular by remember(constraints.maxWidth, density) { mutableStateOf<Int?>(null) }
    var compact by remember(constraints.maxWidth, density) { mutableStateOf<Int?>(null) }
    val fit = when {
      (regular ?: 0) <= room -> Fit.regular
      (compact ?: 0) <= room -> Fit.compact
      else -> Fit.scrolling
    }
    if (fit == Fit.scrolling) {
      Box(Modifier.verticalScroll(rememberScrollState())) { card(true) }
    } else {
      Box(
        // As tall as it likes, to find whether it fits.
        Modifier.wrapContentHeight(unbounded = true).onSizeChanged { if (fit == Fit.regular) regular = it.height else compact = it.height },
      ) {
        card(fit == Fit.compact)
      }
    }
  }
}

private enum class Fit { regular, compact, scrolling }

@Composable
private fun SettingsCard(isCompact: Boolean, close: () -> Unit) {
  val dark = SystemColors.current
  val shape = RoundedRectangle(cornerRadius = 28.0)
  // The grouped list's grey with white rows in light mode; in dark mode a step lighter than the
  // menu, rows lighter again, so the card stands off the dimmed screen behind it.
  val grey = SystemColors.secondarySystemBackground(dark)
  Box(Modifier.padding(20.dp).widthIn(max = 380.dp).fillMaxWidth()) {
    // The card's shadow, of its shape alone: cast once, not again each time a switch moves.
    Box(Modifier.matchParentSize().shadow(color = Color.Black.copy(alpha = 0.18f), radius = 28.0, y = 10.0).background(grey, shape))
    Column(
      modifier = Modifier
        .fillMaxWidth()
        // A press on the card itself is not one outside it.
        .pointerInput(Unit) { detectTapGestures { } }
        .padding(16.dp),
      verticalArrangement = Arrangement.spacedBy(if (isCompact) 12.dp else 16.dp),
    ) {
      Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Text(L("Settings"), style = SettingsText.headline, color = SystemColors.label(dark), modifier = Modifier.semantics { heading() })
        SettingsCloseButton(action = close, modifier = Modifier.align(Alignment.CenterEnd))
      }
      SettingsView(isCompact = isCompact)
    }
  }
}

/// The card's ×, in a circle: where the iPhone has one of Liquid Glass (`CircleCloseButton`), a
/// plain circle in the raised colour with a hairline and a soft shadow.
@Composable
private fun SettingsCloseButton(action: () -> Unit, modifier: Modifier = Modifier) {
  val dark = SystemColors.current
  val label = L("Close")
  val hairline = (1f / LocalDensity.current.density).coerceAtLeast(0.33f).dp
  Box(
    modifier = modifier
      .size(31.dp)
      .shadow(color = Color.Black.copy(alpha = 0.1f), radius = 4.0, y = 2.0)
      .background(if (dark) SystemColors.systemGray4(dark) else Color.White, CircleShape)
      .border(hairline, SystemColors.separator(dark), CircleShape)
      .testTag(A11y.Settings.close)
      .semantics { contentDescription = label }
      .clickable(
        interactionSource = remember { MutableInteractionSource() },
        indication = ripple(bounded = false, radius = 20.dp),
        role = Role.Button,
        onClick = action,
      ),
    contentAlignment = Alignment.Center,
  ) {
    HomeGlyph("xmark", color = SystemColors.label(dark))
  }
}
