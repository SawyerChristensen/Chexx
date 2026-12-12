package com.owlorchard.hexchess

import java.net.URI

/// Which server the app plays on (CLAUDE.md, "Which server"; `AppEnvironment.serverURL` and
/// `localServerURL` in the Swift, where a build setting picks it).
///
/// Staging for every build until launch day, so testers play on staging. On launch day (phase C6
/// of `docs/CLOUDFLARE_PLAN.md`) a release build's turns to `production`,
/// `https://hexchess.owlorchard.com/v1`: change `release` below, and nothing else.
object ServerAddress {
  const val staging = "https://hexchess-staging.owlorchard.com/v1"

  /// The App Store's and Google Play's, from launch day.
  const val production = "https://hexchess.owlorchard.com/v1"

  /// A debug build's.
  const val debug = staging

  /// A release build's: staging until launch day, then `production`.
  const val release = staging

  /// This Mac, as a phone or an emulator names it: `10.0.2.2` is the emulator's name for the
  /// machine it runs on.
  private val thisMac = setOf("127.0.0.1", "localhost", "::1", "[::1]", "10.0.2.2")

  /// The server a build plays on.
  fun of(isDebug: Boolean): String = if (isDebug) debug else release

  /// A server on this Mac, for a debug build launched with `-serverURL <address>`
  /// (`http://10.0.2.2:8787/v1` for `npm run dev` in `Backend/cloudflare`, seen from an emulator):
  /// then the app plays on it, under `-uiTesting` too. Null otherwise.
  ///
  /// - `address`: what followed `-serverURL`, if anything did.
  /// - `isOffline`: under test, when nothing reaches a network but the Mac itself.
  fun local(address: String?, isDebug: Boolean, isOffline: Boolean): String? {
    if (!isDebug || address == null) return null
    val url = try { URI(address) } catch (_: Exception) { return null }
    val host = url.host ?: return null
    if (url.scheme !in setOf("http", "https")) return null
    if (isOffline && host !in thisMac) return null
    return address
  }
}
