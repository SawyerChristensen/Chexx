package com.owlorchard.hexchess

//
//  PlayGamesManager.kt
//  HexChess
//
//  `GameCenterManager.swift`, for Google's side of the phone.
//

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.core.graphics.drawable.toBitmap
import com.google.android.gms.common.images.ImageManager
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.tasks.Task
import java.io.ByteArrayOutputStream
import kotlin.coroutines.cancellation.CancellationException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext

/// Play Games Services: signing in, achievements (and their artwork) and the player's picture.
/// It stands where Game Center stands on the iPhone (`GameCenterManager`). `AppComposition` builds
/// the one the app uses. Main thread only.
///
/// ANDROID: Play Games v2 signs a player in by itself as the game starts, with no sheet of the
/// app's, so there is no sheet to keep for later: `signIn()` asks Play Games to show its own.
/// Everything here ends quietly as "nobody is signed in" where Play Games cannot be had: no
/// Google Play services on the phone, a player who has turned it down, or the placeholder project
/// id the app is built with until the project is made in Play Console
/// (`android/tools/play_games_achievements.md`). The player is then a guest, as on an iPhone
/// without Game Center. Play Games has no page of its own for the player's profile or for
/// "Game Center" as a whole, so `showGameCenter` and `showProfile` are left out; its achievements
/// page is `showAchievements`.
class PlayGamesManager {
  /// Told who is signed in each time Play Games says: at launch, and after `signIn()`.
  /// `AppComposition` moves the account to them.
  var onAuthenticated: (PlayGamesPlayer) -> Unit = {}

  /// Who is signed in to Play Games, nil while nobody is.
  var localPlayer by mutableStateOf<PlayGamesPlayer?>(null)
    private set
  val isAuthenticated: Boolean get() = localPlayer != null

  /// Where Play Games keeps the player's picture, which only its own loader can read.
  private var pictureUri: Uri? = null

  /// Set once the launch's check has answered (signed in or not). Used to tell "not signed in
  /// yet because the check is still in flight" from "not signed in, and we already know that":
  /// callers made while it is in flight are answered when it lands.
  private var hasCompletedInitialAuthenticationAttempt by mutableStateOf(false)
  /// Whether Play Games has said that nobody is signed in to it on this device. False until it
  /// answers at launch, so that a player who is signed in is never asked to sign in.
  val isSignedOut: Boolean get() = hasCompletedInitialAuthenticationAttempt && !isAuthenticated
  private val pendingAuthenticationCallbacks = mutableListOf<() -> Unit>()

  /// Play Games' artwork for the achievements this player has earned, for the profile's list.
  /// Kept for the launch, so that the list asks only once.
  var achievementBadges by mutableStateOf<Map<AchievementID, PlatformImage>>(emptyMap())
    private set

  /// Set when `signIn()` cannot show Play Games' own sign-in: the profile then says where it is.
  var showsSignInHelp by mutableStateOf(false)

  /// The pictures being loaded: Play Games' loader holds its listeners weakly.
  private val imageListeners = mutableSetOf<ImageManager.OnImageLoadedListener>()

  /// Finds out whether Play Games has signed the player in, which v2 does by itself as the app
  /// starts, with no sheet.
  ///
  /// - Parameter presentingViewController: the activity Play Games shows its own UI over.
  fun authenticateLocalPlayer(presentingViewController: Activity? = Platform.currentActivity) {
    // Offline mode: Play Games sign-in is a system handshake that can present its own UI and fail
    // in its own time, neither of which a UI test can rely on. Everything else in this class
    // already no-ops gracefully when the player isn't signed in.
    if (AppEnvironment.isOffline) return
    Platform.scope.launch {
      finishAuthenticating(player = presentingViewController?.let { signedInPlayer(it, asking = false) })
    }
  }

  private fun finishAuthenticating(player: PlayGamesPlayer?) {
    localPlayer = player
    hasCompletedInitialAuthenticationAttempt = true
    val callbacks = pendingAuthenticationCallbacks.toList()
    pendingAuthenticationCallbacks.clear()
    callbacks.forEach { it() }
    if (player != null) onAuthenticated(player)
  }

  /// The profile's "Sign In to Play Games": Play Games' own sign-in, over the app; word of where to
  /// sign in (`showsSignInHelp`) where it cannot be shown at all. A player signed in already,
  /// whose account did not move to Play Games (offline, say), gets another try at that instead.
  /// A player who closes Play Games' sign-in stays a guest, and is told nothing.
  fun signIn() {
    localPlayer?.let { return onAuthenticated(it) }
    val activity = Platform.currentActivity
    if (activity == null || !isConfigured || AppEnvironment.isOffline) {
      showsSignInHelp = true
      return
    }
    Platform.scope.launch {
      val player = try {
        signedInPlayer(activity, asking = true, quietly = false)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        Log.i(tag, "Play Games could not sign in: $e")
        showsSignInHelp = true
        null
      }
      if (player != null) finishAuthenticating(player)
    }
  }

  /// Who Play Games has signed in, nil for nobody. `asking` shows Play Games' sign-in to a player
  /// who is not; `quietly` turns every failure into nobody.
  private suspend fun signedInPlayer(activity: Activity, asking: Boolean, quietly: Boolean = true): PlayGamesPlayer? {
    try {
      if (!isConfigured) return null
      initialize()
      val client = PlayGames.getGamesSignInClient(activity)
      val result = (if (asking) client.signIn() else client.isAuthenticated).await()
      if (!result.isAuthenticated) return null
      val player = PlayGames.getPlayersClient(activity).currentPlayer.await()
      pictureUri = player.hiResImageUri ?: player.iconImageUri
      return PlayGamesPlayer(id = player.playerId, alias = player.displayName)
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      if (!quietly) throw e
      // No Google Play services, an old Play Games, no network: a guest.
      Log.i(tag, "Play Games signed nobody in: $e")
      return null
    }
  }

  /// Report an achievement to Play Games, which shows its own banner for one newly earned.
  /// One whose id the app does not have yet (`PlayAchievementIds`) is skipped.
  fun reportAchievement(achievement: AchievementID) {
    val activity = Platform.currentActivity ?: return
    if (!isAuthenticated) return
    val id = playId(of = achievement) ?: return
    try {
      PlayGames.getAchievementsClient(activity).unlock(id)
    } catch (e: Exception) {
      Log.i(tag, "Error reporting achievement ${achievement.rawValue}: $e")
    }
  }

  /// Reports achievements earned before: after an account moves to Play Games, so that it hears
  /// of what was earned as a guest, or on an iPhone.
  ///
  /// ANDROID: Play Games has no way to report one without its banner, so each of these that Play
  /// Games had not heard of shows one, where Game Center is told quietly.
  fun reportEarlierAchievements(achievements: List<AchievementID>) {
    for (achievement in achievements) reportAchievement(achievement = achievement)
  }

  /// Play Games' proof that the player signed in is who they say: a server auth code, which the
  /// server trades with Google for the player's id (`docs/CLOUDFLARE_PLAN.md` §3.1). Fresh each
  /// time: Google takes one once.
  ///
  /// ANDROID: asked without the `openid` scope (`AuthScope.OPEN_ID`), which would let the server
  /// join the player to an iPhone account that linked Google (§3.4), since Play Games then asks
  /// the player's consent in a sheet at launch. Linking a Google account for players coming from
  /// an iPhone is still to do.
  suspend fun identityProof(): SignInProof.playGames {
    val activity = Platform.currentActivity
    if (!isAuthenticated || activity == null) throw AccountError.other("Play Games is signed out.")
    val client = serverClientId ?: throw AccountError.other("Play Games has no server client id.")
    val code = PlayGames.getGamesSignInClient(activity).requestServerSideAccess(client, false).await()
    return SignInProof.playGames(serverAuthCode = code)
  }

  /// The player's Play Games picture. Nil without Play Games or a picture, or where it cannot be
  /// loaded, as it may not be with no internet.
  suspend fun photo(): PlatformImage? {
    if (!isAuthenticated) return null
    return pictureUri?.let { image(at = it) }
  }

  /// The player's Play Games picture as `Account.setAvatar` takes it: a JPEG 128 pixels square,
  /// small enough that the leaderboard can read a hundred. Nil without a picture.
  suspend fun avatar(): ByteArray? {
    val photo = photo() ?: return null
    return withContext(Dispatchers.Default) { squareJPEG(photo, side = 128, quality = 0.75) }
  }

  /// Loads the Play Games profile picture (if available).
  /// - Parameter completion: called on the main thread with the picture, or nil on failure.
  fun loadPlayGamesProfileImage(completion: (PlatformImage?) -> Unit) {
    if (!isAuthenticated) {
      if (!hasCompletedInitialAuthenticationAttempt && !AppEnvironment.isOffline) {
        // The launch's check may still be in flight: answer once it lands instead of failing.
        pendingAuthenticationCallbacks.add { loadPlayGamesProfileImage(completion) }
      } else {
        completion(null)
      }
      return
    }
    Platform.scope.launch { completion(photo()) }
  }

  /// Opens the player's achievements in Play Games, over the app.
  fun showAchievements() {
    val activity = Platform.currentActivity ?: return
    if (!isAuthenticated) return
    Platform.scope.launch {
      try {
        val intent = PlayGames.getAchievementsClient(activity).achievementsIntent.await()
        @Suppress("DEPRECATION")
        activity.startActivityForResult(intent, achievementsRequest)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        Log.i(tag, "Play Games' achievements could not be shown: $e")
      }
    }
  }

  // MARK: - Achievement artwork

  /// Loads Play Games' artwork for the achievements given (earned ones only) that it has not
  /// loaded already, into `achievementBadges`.
  suspend fun loadAchievementBadges(`for`: List<AchievementID>) {
    val missing = `for`.toSet() - achievementBadges.keys
    val activity = Platform.currentActivity
    if (!isAuthenticated || missing.isEmpty() || activity == null) return
    val wanted = missing.mapNotNull { achievement -> playId(of = achievement)?.let { it to achievement } }.toMap()
    if (wanted.isEmpty()) return
    val pictures = mutableMapOf<AchievementID, Uri>()
    try {
      val buffer = PlayGames.getAchievementsClient(activity).load(false).await().get() ?: return
      try {
        for (achievement in buffer) {
          val id = wanted[achievement.achievementId] ?: continue
          achievement.unlockedImageUri?.let { pictures[id] = it }
        }
      } finally {
        buffer.release()
      }
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      Log.i(tag, "Error loading achievement descriptions: $e")
      return
    }
    val loaded = pictures.mapNotNull { (id, uri) -> image(at = uri)?.let { id to it } }
    if (loaded.isNotEmpty()) achievementBadges = achievementBadges + loaded
  }

  // MARK: - Play Games' own

  /// A picture Play Games keeps, which only its loader can read. Nil where it cannot.
  private suspend fun image(at: Uri): PlatformImage? = suspendCancellableCoroutine { answer ->
    lateinit var listener: ImageManager.OnImageLoadedListener
    listener = ImageManager.OnImageLoadedListener { _, drawable, isRequested ->
      imageListeners.remove(listener)
      val picture = try {
        if (isRequested) drawable?.toBitmap() else null
      } catch (_: Exception) {
        null
      }
      if (answer.isActive) answer.resume(picture)
    }
    imageListeners.add(listener)
    answer.invokeOnCancellation { imageListeners.remove(listener) }
    try {
      ImageManager.create(Platform.context).loadImage(listener, at)
    } catch (e: Exception) {
      imageListeners.remove(listener)
      if (answer.isActive) answer.resume(null)
    }
  }

  /// Play Games' id for an achievement, from the string resource that holds it; nil until the
  /// achievements are made in Play Console and their ids put in the app.
  private fun playId(of: AchievementID): String? =
    of.playGamesResourceNames.firstNotNullOfOrNull { string(named = it) }

  /// The game server's OAuth client (a web client id), which the auth code is made out to.
  private val serverClientId: String? get() = string(named = "play_games_server_client_id")

  /// Whether the app has a Play Games project at all: the placeholder id it is built with until
  /// the project is made is no project, and Play Games is then never started.
  private val isConfigured: Boolean
    get() = Platform.isInstalled && string(named = "play_games_app_id").let { it != null && it.length > 4 && it.all(Char::isDigit) }

  /// A string resource by its name, nil where the app has none of that name or it is empty: the
  /// Play Games ids are resources that come later, and the app builds and runs without them.
  private fun string(named: String): String? {
    val context = Platform.context
    @Suppress("DiscouragedApi")
    val resource = context.resources.getIdentifier(named, "string", context.packageName)
    return if (resource == 0) null else context.getString(resource).trim().ifEmpty { null }
  }

  private fun initialize() {
    if (isInitialized) return
    PlayGamesSdk.initialize(Platform.context)
    isInitialized = true
  }

  companion object {
    private const val tag = "PlayGames"
    private const val achievementsRequest = 9003
    /// Play Games is started once for the process, before anything else of it is used.
    private var isInitialized = false

    /// The middle square of the picture, `side` pixels across, as a JPEG
    /// (`PlatformImage.squareJPEG`). On white: a picture with clear corners would otherwise get
    /// black ones.
    fun squareJPEG(image: PlatformImage, side: Int, quality: Double): ByteArray? {
      val length = minOf(image.width, image.height)
      if (length <= 0) return null
      val middle = Rect((image.width - length) / 2, (image.height - length) / 2, (image.width + length) / 2, (image.height + length) / 2)
      val square = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
      val canvas = Canvas(square)
      canvas.drawColor(Color.WHITE)
      canvas.drawBitmap(image, middle, Rect(0, 0, side, side), Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
      val data = ByteArrayOutputStream()
      return if (square.compress(Bitmap.CompressFormat.JPEG, (quality * 100).toInt(), data)) data.toByteArray() else null
    }
  }
}

/// A Google Play services task, awaited.
private suspend fun <T> Task<T>.await(): T = suspendCancellableCoroutine { answer ->
  addOnCompleteListener { task ->
    val error = task.exception
    when {
      !answer.isActive -> Unit
      error != null -> answer.resumeWithException(error)
      task.isCanceled -> answer.cancel()
      else -> answer.resume(task.result)
    }
  }
}

/// The app's one `PlayGamesManager`, as the Swift's environment object: `AppComposition` provides it.
val LocalPlayGamesManager = staticCompositionLocalOf<PlayGamesManager> { error("No PlayGamesManager: wrap the view in composed(by:)") }
