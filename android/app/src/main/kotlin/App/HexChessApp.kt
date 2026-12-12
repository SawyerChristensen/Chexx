package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember

/// The app's root (`HexChessApp.swift`): the home screen, in the app's theme and the window's
/// shape, with the app's long-lived objects handed down (`AppComposition`).
///
/// A link the app is opened with goes to `AppLinks` (`MainActivity`), which the home screen takes
/// it from: the Swift's `onOpenURL`.
// ANDROID: no launch curtain (the system's own splash stands in), no Mac window and no board
// trial scheme.
@Composable
fun HexChessApp(
  /// The app's objects. Built here once for the window's life, which a turn or a fold does not
  /// end, unless whoever outlives the window hands in its own.
  /// `MainActivity` hands in the process's own (`Platform.composition`); a `@Preview` builds one.
  composition: AppComposition? = null,
) {
  val app = composition ?: remember { AppComposition() }
  HexChessTheme {
    ReadsWindowShape {
      Composed(by = app) {
        HomeView()
        // Play Games signs in once the home screen is up: with no sign-in page, a player without
        // it stays a guest.
        LaunchedEffect(app) { if (!AppEnvironment.isOffline) app.playGames.authenticateLocalPlayer() }
      }
    }
  }
}
