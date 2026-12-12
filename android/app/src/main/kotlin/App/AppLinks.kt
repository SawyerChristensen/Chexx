package com.owlorchard.hexchess

import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/// A link the app was opened with (`onOpenURL` in the Swift's `HomeView`): a hosted game's invite,
/// `https://owlorchard.com/hexchess/join/ABCDEF` (`GameLink`), or a finished game to step through,
/// `https://owlorchard.com/hexchess/game?…` (`SharedGame`). `HomeView` takes `pending` and clears it.
/// A debug launch can stand in for the tap: `--es invite <link>` (`LaunchArguments`).
object AppLinks {
  var pending: String? by mutableStateOf(null)

  fun open(intent: Intent?) {
    val link = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.dataString
      ?: LaunchArguments.argument(after = "-invite")
    if (link != null) pending = link
  }
}
