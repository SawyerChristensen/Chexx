package com.owlorchard.hexchess

import android.content.Intent

/// The launch arguments a debug build takes, as the iOS app takes them from its scheme or from
/// `simctl launch` (`AppEnvironment.LaunchArgument`) — here, extras on the intent that starts the
/// app:
///
///     adb shell am start -n com.owlorchard.hexchess/.MainActivity --ez uiTesting true
///
/// The names are the iOS ones without their leading dash. Release builds read none of them.
///
/// The process chooses by them once, the first time anything asks (offline or the server:
/// `AppEnvironment.isOffline`, `AppComposition`). Arguments that arrive after that are too late to
/// follow, and ignoring them is dangerous: on 11 December 2026 Android restarted the window by
/// itself after a reinstall, with no arguments, a moment before `am start` delivered
/// `uiTesting`, and a run meant to be offline signed in on staging. So `read` says when it is too
/// late, and `MainActivity` starts the process over with the arguments (`tools/run-offline.sh`
/// is how to start it and be sure).
object LaunchArguments {
  private var values: Map<String, String> = emptyMap()

  /// Something has asked: the process has chosen, and what it chose by can no longer change.
  private var wasAsked = false

  /// The extras that are launch arguments at all. A notification's tap or a shortcut carries
  /// extras of its own, which are none of these and change nothing here.
  private val names: Set<String> by lazy { AppEnvironment.LaunchArgument.entries.map { it.rawValue.removePrefix("-") }.toSet() }

  /// Takes `intent`'s arguments. False when they differ from what the process has already chosen
  /// by: the caller starts the process again with them.
  fun read(intent: Intent?): Boolean {
    if (!BuildConfig.DEBUG) return true
    val extras = intent?.extras
    @Suppress("DEPRECATION")
    val arriving = extras?.keySet().orEmpty().filter { it in names }.associateWith { extras?.get(it)?.toString() ?: "" }
    if (arriving == values) return true
    // An intent with none, to a window already up (a link, a notification): not a launch.
    if (arriving.isEmpty() && wasAsked) return true
    if (wasAsked) return false
    values = arriving
    return true
  }

  /// `ProcessInfo.processInfo.arguments.contains("-Name")`.
  fun contains(name: String): Boolean {
    wasAsked = true
    return values[name.removePrefix("-")]?.let { it != "false" } ?: false
  }

  /// The argument after `-Name`.
  fun argument(after: String): String? {
    wasAsked = true
    return values[after.removePrefix("-")]?.takeIf { it.isNotEmpty() && it != "true" && it != "false" }
  }
}
