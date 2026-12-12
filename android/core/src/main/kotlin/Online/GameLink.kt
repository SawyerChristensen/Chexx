package com.owlorchard.hexchess

import java.net.URI

/// A game's invite: its code as a link, `https://owlorchard.com/hexchess/join/ABCDEF`, which Share
/// Code sends beside the code in words (`HostMenu`), as Pocket Poker's private tables go out on
/// pocketpoker.app.
///
/// Where Hex Chess is installed, the system hands the link to the app (on Android an intent filter
/// for `https://owlorchard.com/hexchess/join/`, verified by the site's `assetlinks.json`), and Join
/// takes the code and joins (`JoinMenu`). Anywhere else the link is a page on the studio's site
/// with the code and the store (the OwlOrchardWebsite repository, `build_hexchess_invite` in
/// `tools/build.py`). A link tapped before the app is installed is not remembered through the
/// install: the friend taps it again, or types the code. The link is a plain web address, so an
/// iPhone and an Android phone open the same ones. Under test, `-invite <link>` at launch stands
/// in for the tap.
///
/// A link is a `String` here, where the Swift has a `URL`.
object GameLink {
  /// Where invites go out: Hex Chess's part of the studio's site.
  const val home = "https://owlorchard.com/hexchess/join"

  private const val host = "owlorchard.com"

  /// The link to pass on for `code`'s game.
  fun url(code: String): String = "$home/$code"

  /// The code `url` invites to, or null if it is no invite.
  fun code(from: String): String? {
    val url = try { URI(from) } catch (_: Exception) { return null }
    if (url.scheme?.lowercase() != "https" || url.host?.lowercase() != host) return null
    // As Foundation's `pathComponents`: the slash it starts with, and one it may end with, are no parts.
    val path = (url.path ?: return null).removePrefix("/").removeSuffix("/").split("/")
    if (path.size != 3 || path[0] != "hexchess" || path[1] != "join") return null
    // A code and nothing else: no character taken out to make one.
    val code = cleaned(path[2])
    return if (code.length == length && code.length == path[2].length) code else null
  }

  // ANDROID: `CodeSlots.length` and `CodeSlots.cleaned` in the Swift, a view of the app's, which
  // `:core` cannot see: the same two here.

  /// Six capital letters, as 1.x and the server make them.
  private const val length = 6

  /// What can be part of a code, typed in any case: its letters, made capitals, and no more of
  /// them than a code has.
  private fun cleaned(text: String): String = text.uppercase().filter { it in 'A'..'Z' }.take(length)
}
