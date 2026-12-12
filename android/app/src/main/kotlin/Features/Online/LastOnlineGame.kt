package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/// The online game the menu offers to resume: 1.x's `mostRecentGameId`, so the key is the
/// iPhone's.
///
/// ANDROID: in the Swift this is in `OnlinePlayer.swift`, whose `OnlinePlayer` is `:core`'s here;
/// this is kept in `UserDefaults` and watched by the menu, both the app's, so it is the app's. It
/// is made from what reads and writes the code, so that a unit test on the Mac's JVM, which has no
/// `UserDefaults`, can keep it in memory: `LastOnlineGame(defaults = …)` is the Swift's.
class LastOnlineGame(read: () -> String?, private val write: (String?) -> Unit) {
  /// Kept under 1.x's key, so a game begun on 1.x can be resumed.
  constructor(defaults: UserDefaults) : this(
    read = { defaults.string(`for` = SettingsKey.mostRecentGameId) },
    write = { defaults.set(it, `for` = SettingsKey.mostRecentGameId) },
  )

  private var kept: String? by mutableStateOf(read()?.takeIf { it.isNotEmpty() })

  /// Nil when there is none.
  var code: String?
    get() = kept
    set(value) {
      kept = value
      write(value)
    }

  companion object {
    /// Kept nowhere, and empty at first: for a test, and a preview.
    fun inMemory(): LastOnlineGame = LastOnlineGame(read = { null }, write = {})
  }
}
