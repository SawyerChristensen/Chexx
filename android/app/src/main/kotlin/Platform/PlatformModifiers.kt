package com.owlorchard.hexchess

import android.graphics.Bitmap
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.input.KeyboardCapitalization
import kotlinx.coroutines.flow.distinctUntilChanged

// What the iOS app keeps in Platform/ — PlatformModifiers.swift, PlatformColors.swift and
// PlatformImage.swift — as far as it has a meaning on Android: the keyboard's frame, the keyboard
// for a table's code, the system's background, and a picture held as a bitmap.
//
// Left behind, having none here: `navigationBarHiddenIfAvailable` (there's no navigation bar to
// hide), `onVerticalBarChange`, `onVerticalBarEdgeChange` and `screenUnderVerticalBar` (the column
// down the side of an iPhone Duo's screen, which Android has no like of), and the Mac's window
// (`macWindow`, `macWindowResizability`, `MacWindow`).

// MARK: PlatformModifiers.swift

/// Calls `action` with where the top of the software keyboard is in this view's window, in
/// points, whenever it moves: `Double.POSITIVE_INFINITY` once it's away, and for a keyboard that
/// isn't docked along the window's bottom — a floating one takes no room, and reports none.
///
/// Where it's going, not where it is on the way: Android moves the keyboard's inset a frame at a
/// time, and what's told here is where that ends, as iOS tells of a keyboard's frame once, ahead
/// of its move, for whoever listens to move with it. The window has to be laid out edge to edge
/// (`enableEdgeToEdge`), as the app's is.
@OptIn(ExperimentalLayoutApi::class)
fun Modifier.onKeyboardFrameChange(action: (top: Double) -> Unit): Modifier = composed {
  val density = LocalDensity.current
  val view = LocalView.current
  val keyboard = WindowInsets.imeAnimationTarget
  val told by rememberUpdatedState(action)
  LaunchedEffect(keyboard, density, view) {
    snapshotFlow { keyboard.getBottom(density) }
      .distinctUntilChanged()
      .collect { bottom ->
        // An empty inset is no keyboard: read as one whose top was the top of the screen, it would
        // lift the table off it for good.
        told(if (bottom < 1) Double.POSITIVE_INFINITY else (view.rootView.height - bottom) / density.density.toDouble())
      }
  }
  this
}

/// Keyboard setup for short uppercase codes (table codes, invites): what a `BasicTextField` for
/// one takes as its `keyboardOptions`. The Swift's `codeEntryKeyboard()`.
val codeEntryKeyboard: KeyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false)

// MARK: PlatformColors.swift

/// The system's base background. The app is drawn dark whatever the phone is set to, so it's the
/// black iOS has in dark mode.
val Color.Companion.platformBackground: Color get() = black

// MARK: PlatformImage.swift

/// A picture held in memory, as the Swift holds a `UIImage`: a bitmap.
typealias PlatformImage = Bitmap

/// SwiftUI's `Image(platformImage:)`, resizable: a picture the app has drawn or been handed,
/// filling the frame its modifier gives it the way `contentScale` says — as `Image("name")` does a
/// picture from the catalogs (AppleImages.kt).
@Composable
fun Image(
  platformImage: PlatformImage,
  modifier: Modifier = Modifier,
  contentScale: ContentScale = ContentScale.Fit,
  alignment: Alignment = Alignment.Center,
  alpha: Float = 1f,
  template: Color? = null,
) {
  val bitmap = remember(platformImage) { platformImage.asImageBitmap() }
  androidx.compose.foundation.Image(
    bitmap, contentDescription = null, modifier = modifier, alignment = alignment, contentScale = contentScale, alpha = alpha,
    colorFilter = template?.let { ColorFilter.tint(it) }, filterQuality = FilterQuality.High,
  )
}
