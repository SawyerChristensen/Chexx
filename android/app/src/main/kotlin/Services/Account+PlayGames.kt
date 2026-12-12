package com.owlorchard.hexchess

import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.launch

// `Account+GameCenter.swift`. ANDROID: Play Games Services stands where Game Center stands
// (PORTING.md §4), so `GameCenterPlayer` is `PlayGamesPlayer` and `adoptGameCenter` is
// `adoptPlayGames`. The user-defaults keys keep the iPhone's names (`gameCenterPlayerID`).

/// Who is signed in to Play Games on this device.
data class PlayGamesPlayer(
  /// Play Games' player id: the same on every device, in this game.
  val id: String,
  /// The name the player goes by in Play Games.
  val alias: String,
)

/// Signs this device in with the Play Games player, each time Play Games says who is signed in.
///
/// The app's half of it: send Play Games' proof and adopt the answer. The server applies the
/// rules for one player's two accounts in one go (`docs/CLOUDFLARE_PLAN.md` §3.4): a guest's
/// account becomes the player's, or gives way to the one they have; of two accounts with history,
/// the older is kept and the newer's earnings go into it; an account holding another Play Games
/// player is someone else's, and the device moves to this player's own. Where the proof names the
/// Google account behind the player and an iPhone account has linked it, the two are one person's
/// too. Whichever it is, the account goes by the player's Play Games name, which the server
/// reads with the proof.
///
/// With the same player as already this launch, it asks the server nothing.
///
/// - Parameter proof: Play Games' server auth code, fetched only when it is needed: Google takes
///   each one once.
/// - Returns: whether the account changed, so that Play Games needs telling of achievements.
suspend fun Account.adoptPlayGames(player: PlayGamesPlayer, proof: suspend () -> SignInProof.playGames): Boolean {
  if (playGamesPlayer == player && isPlayGamesAccount) return false
  if (isMovingToPlayGames) return false
  isMovingToPlayGames = true
  try {
    launchSignIn?.join()
    val result = backend.signIn(proof())
    adopt(result)
    playGamesPlayer = player
    defaults.set(player.id, SettingsKey.gameCenterPlayerID)
    return result.happened != SignInHappening.signedIn
  } catch (e: CancellationException) {
    throw e
  } catch (e: Exception) {
    Account.log("Error signing in with Play Games: ${e.message}")
    return false
  } finally {
    isMovingToPlayGames = false
  }
}

/// Keeps `photo`, `player`'s Play Games picture made small (`NearbyPhoto`), on the device, for
/// games nearby, which may be played where it cannot be loaded.
fun Account.keepNearbyPhoto(photo: ByteArray, of: PlayGamesPlayer) {
  defaults.set(photo, SettingsKey.nearbyPhoto)
  defaults.set(of.id, SettingsKey.nearbyPhotoPlayerID)
}

/// Keeps the Google account's picture, made small (`NearbyPhoto`), on the device for games
/// nearby, as Play Games' is: loaded once for each picture the server names, whenever it names
/// one this device has not kept.
fun Account.keepGooglePicture() {
  val url = profileImageURL ?: return
  if (url == loadingPicture || url == defaults.string(SettingsKey.nearbyGooglePhotoURL)) return
  loadingPicture = url
  Platform.scope.launch {
    val photo = smallPicture(url)
    if (loadingPicture == url) loadingPicture = null
    // Not if the account has moved on to another picture, or none, while it loaded.
    if (photo == null || profileImageURL != url) return@launch
    defaults.set(photo, SettingsKey.nearbyGooglePhoto)
    defaults.set(url, SettingsKey.nearbyGooglePhotoURL)
  }
}

/// The photo the player nearby sees: the profile's picture (`picture`), as it was kept on this
/// device, the Google account's where one is linked, else the Play Games player's this account
/// is. Nil for a guest, or if theirs has never loaded on this device. Asks nothing of the
/// server, so it is there offline.
val Account.nearbyPhoto: ByteArray?
  get() {
    if (!isLoggedIn) return null
    val url = profileImageURL
    if (url != null && url == defaults.string(SettingsKey.nearbyGooglePhotoURL)) {
      defaults.data(SettingsKey.nearbyGooglePhoto)?.let { return it }
    }
    val id = defaults.string(SettingsKey.gameCenterPlayerID) ?: return null
    if (id != defaults.string(SettingsKey.nearbyPhotoPlayerID)) return null
    return defaults.data(SettingsKey.nearbyPhoto)
  }

/// The player's picture, as their own seat in a game and the profile show it: their Google
/// account's where one is linked, else their Play Games picture. None for a guest. Opponents and
/// the leaderboard are shown the same one (`WorkerServer`).
val Account.picture: PlayerPhoto?
  get() = profileImageURL?.let { PlayerPhoto.url(it) } ?: nearbyPhoto?.let { PlayerPhoto.jpeg(it) }

/// A made-up player for a server on the Mac, in place of Play Games, which an emulator under
/// test does not have (`-devPlayer`). The server treats them as a Play Games player.
suspend fun Account.adoptDevPlayer(named: String) {
  signIn(SignInProof.dev(name = named))
}
