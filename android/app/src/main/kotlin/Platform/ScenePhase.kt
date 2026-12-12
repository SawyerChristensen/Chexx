package com.owlorchard.hexchess

import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ProcessLifecycleOwner

/// SwiftUI's `ScenePhase`, for the app's one window: whether the player is looking at the app
/// (`active`), it's on screen with something of the system's over it (`inactive`: Play's purchase
/// sheet, a permission prompt, the notification shade over a paused activity), or it's out of sight
/// (`background`).
///
///     @Environment(\.scenePhase) var scenePhase       val scenePhase = LocalScenePhase.current
///     .onChange(of: scenePhase) { _, phase in … }     OnChange(scenePhase) { _, phase -> … }
///
/// Read from the app's activities together (`ProcessLifecycleOwner`), not from one activity's own
/// lifecycle: an ad or the store's sheet is an activity of its own over `MainActivity`, which an
/// iPhone shows over the same scene without its phase changing, and an activity made again for a
/// change of configuration goes away and comes back in a moment. The process's lifecycle waits
/// 700 ms before it pauses or stops, so neither is seen as the app being left.
enum class ScenePhase {
  background, inactive, active;

  companion object {
    /// The phase now, as Compose state. Active until `watch()` is called, and in a `@Preview`.
    var current by mutableStateOf(active)
      private set

    private var watching = false
    private val observers = mutableListOf<(ScenePhase) -> Unit>()

    /// Follows the app's activities from now on. Called once, as the app is made (`PocketPokerApp`).
    /// Main thread only.
    fun watch() {
      if (watching) return
      watching = true
      val lifecycle = ProcessLifecycleOwner.get().lifecycle
      current = phase(lifecycle.currentState)
      lifecycle.addObserver(LifecycleEventObserver { _, event -> change(to = phase(event.targetState)) })
    }

    /// `.onChange(of: scenePhase)` outside a view: `action` is called on the main thread with each new
    /// phase as it comes, not with the one there is now.
    fun onChange(action: (ScenePhase) -> Unit) {
      observers.add(action)
    }

    private fun change(to: ScenePhase) {
      if (to == current) return
      current = to
      for (observer in observers.toList()) observer(to)
    }

    private fun phase(state: Lifecycle.State): ScenePhase = when {
      state.isAtLeast(Lifecycle.State.RESUMED) -> active
      state.isAtLeast(Lifecycle.State.STARTED) -> inactive
      else -> background
    }
  }
}

/// `@Environment(\.scenePhase)`: provided round the window (`PocketPokerApp.body`).
val LocalScenePhase = compositionLocalOf { ScenePhase.active }
