package com.owlorchard.hexchess

/// The person on this device, as online play needs them.
interface OnlinePlayer {
  /// Their id on the server. A guest has one too. Null while nobody is signed in, not even as a
  /// guest, which happens only without a network.
  val playerID: String?

  /// The same, once the sign-in under way at launch has finished.
  suspend fun signedIn(): String?

  /// A guest has no rating: their games do not count.
  val isGuest: Boolean

  /// The server has their new rating, which their profile shows.
  fun ratingChanged(to: Int)
}

// ANDROID: the Swift file's `LastOnlineGame` is not here: it is kept in `UserDefaults` and watched
// by the menu, both the app's, so it is ported with the lobby in `:app`.
