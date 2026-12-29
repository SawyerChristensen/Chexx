package com.owlorchard.hexchess

import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import java.security.MessageDigest
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/// The player on this device: who the server knows them as, and the profile the app shows.
///
/// There is one, built by `AppComposition`. Everyone has an account on the server, a guest too
/// (`docs/CLOUDFLARE_PLAN.md` §3.1): at launch the device signs in with its own secret, as its guest
/// or whoever it was signed in as. The profile is kept in user defaults too, under the iPhone's
/// keys, so that it shows at once and without a network; the server's copy wins when it comes.
/// Everything that reaches the server goes through an `AccountBackend`.
///
/// A player with Play Games is signed in with it (`adoptPlayGames`, in `Account+PlayGames`), as an
/// iPhone's is with Game Center; the server decides what becomes of the account here.
///
/// Main thread only, as the Swift is on its main actor: its work runs on `Platform.scope`.
///
/// ANDROID: no Sign in with Apple (`signInWithAppleRequest`, `signInWithAppleCompletion`), which
/// Android does not have. `signInWithGoogle` and `linkGoogle` are here and tested, but nothing
/// offers them yet: `AppComposition` has no Google sign-in sheet to hand in as `googleIDToken`
/// (Credential Manager is still to add), so both say that signing in needs the internet.
class Account(
  // Not private, for `Account+PlayGames`. Nothing else uses them.
  val backend: AccountBackend,
  val defaults: UserDefaults = UserDefaults.standard,
  /// The flag a signed-in player starts with (`Country.ofDevice`).
  private val deviceCountry: String? = null,
  /// Google's sign-in sheet, handing back the ID token the server checks. Offline, it says so.
  private val googleIDToken: suspend () -> String = { throw AccountError.other("Signing in needs the internet.") },
  /// Loads a picture from its link and makes it small for games nearby (`NearbyPhoto`). Offline,
  /// nothing.
  val smallPicture: suspend (String) -> ByteArray? = { null },
) : OnlinePlayer {
  private var loggedInState by mutableStateOf(defaults.bool(SettingsKey.isLoggedIn))

  /// Not a guest: a Play Games (or Game Center) player, or a 1.x account signed in with Apple,
  /// Google or email.
  var isLoggedIn: Boolean
    get() = loggedInState
    private set(value) {
      loggedInState = value
      defaults.set(value, SettingsKey.isLoggedIn)
    }

  /// The ways into the account: Play Games, and Google or Game Center for an iPhone, say.
  var providers by mutableStateOf<Set<AccountProvider>>(emptySet())
    private set
  var displayName by mutableStateOf("")
    private set

  /// The picture of the Google account linked, shown ahead of Play Games' (`picture`).
  var profileImageURL by mutableStateOf<String?>(null)
    private set

  // Under a name of its own: a `country` with a setter would be `setCountry` twice over.
  private var countryState by mutableStateOf("")

  /// A country code, such as "PL", or empty.
  val country: String get() = countryState
  var elo by mutableStateOf(Elo.start)
    private set

  /// Shown on the profile page: what went wrong signing in or linking.
  var errorMessage by mutableStateOf("")

  /// Called when this device's player leaves it: what was earned here goes with them.
  var onSignOut: () -> Unit = {}

  /// The Google picture being made small now, so that each is loaded once.
  var loadingPicture: String? = null

  /// The launch's sign-in with the device's secret, which every later sign-in waits for.
  var launchSignIn: Job? = null
    private set

  /// Set while `adoptPlayGames` runs, so that Play Games saying so twice does not run it twice.
  var isMovingToPlayGames = false

  /// The Play Games player this account was signed in with this launch.
  var playGamesPlayer: PlayGamesPlayer? = null

  init {
    if (isLoggedIn) loadFromDevice()
    launchSignIn = Platform.scope.launch { signInOnLaunch() }
  }

  /// Signed in with Play Games, which is then the way to sign out too.
  val isPlayGamesAccount: Boolean
    get() = providers.contains(AccountProvider.playGames) || providers.contains(AccountProvider.dev)

  /// The Swift's name for the same: an account its platform's game service signed in. Here that
  /// is Play Games; an account that has Game Center alone was reached some other way.
  val isGameCenterAccount: Boolean get() = isPlayGamesAccount

  val hasGoogle: Boolean get() = providers.contains(AccountProvider.google)

  // MARK: - The profile

  /// The name the player chose, on the profile page. A Play Games player has no say: the server
  /// names them after their Play Games name at each sign-in.
  fun rename(to: String) {
    val name = to
    if (name.isEmpty() || name == displayName) return
    displayName = name
    defaults.set(name, SettingsKey.displayName)
    change { it.update(name = name, country = null) }
  }

  fun setCountry(code: String) {
    if (code.isEmpty() || code == country) return
    countryState = code
    defaults.set(code, SettingsKey.country)
    change { it.update(name = null, country = code) }
  }

  /// The player's Play Games picture, a small square JPEG, which the leaderboard and their
  /// opponents show beside their name. Put up only when it differs from the one the server has.
  fun setAvatar(jpeg: ByteArray) {
    val digest = sha256(jpeg)
    Platform.scope.launch {
      launchSignIn?.join()
      if (backend.player?.avatar != null && defaults.string(SettingsKey.avatar) == digest) return@launch
      try {
        backend.setAvatar(jpeg)
        defaults.set(digest, SettingsKey.avatar)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        log("Error putting the photo up: ${e.message}")
      }
    }
  }

  /// The token Google gives this device for push notifications, at every launch.
  fun setDeviceToken(token: String) {
    defaults.set(token, SettingsKey.deviceToken)
    syncTurnNotifications()
  }

  /// Makes the server match Settings ▸ Online Turn Notification for this device
  /// (`docs/CLOUDFLARE_PLAN.md` §7.4). Each device has its own row there, so another of the
  /// player's phones keeps its own choice. Also runs at every launch, and on every sign-in,
  /// which mends a change that failed for want of a network.
  fun syncTurnNotifications(): Job? {
    val token = defaults.string(SettingsKey.deviceToken) ?: return null
    return Platform.scope.launch {
      launchSignIn?.join()
      val isOn = defaults.bool(SettingsKey.playerTurnNotifEnabled)
      try {
        backend.setDevice(token = token, turnNotifications = isOn)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        log("Error updating the turn notifications: ${e.message}")
      }
    }
  }

  /// What the server keeps of the player's achievements; nil without a network.
  suspend fun earnings(): ServerPlayer? {
    launchSignIn?.join()
    return try {
      backend.refresh()
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      log("Error loading the player's achievements: ${e.message}")
      null
    }
  }

  /// Adds to the achievements the server keeps. `kept` hears the progress it has after, if it
  /// answers.
  fun report(achievements: AchievementReport, kept: (AchievementProgress) -> Unit = {}) {
    change { kept(it.report(achievements)) }
  }

  /// The profile as the server has it now.
  suspend fun loadFromServer() {
    launchSignIn?.join()
    try {
      adopt(backend.refresh())
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      log("Error loading the profile: ${e.message}")
    }
  }

  // MARK: - Signing in

  /// A player coming from an iPhone with Google lands on the account they have.
  suspend fun signInWithGoogle(): Boolean {
    return try {
      val token = googleIDToken()
      signIn(SignInProof.google(idToken = token))
      isLoggedIn
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      errorMessage = message(e)
      false
    }
  }

  /// Adds a Google account to this one, so that the player can sign in to it on an iPhone. A
  /// Google account that has a Hex Chess account already is the same person's: the server makes
  /// the two one.
  suspend fun linkGoogle() {
    try {
      val token = googleIDToken()
      val result = backend.link(SignInProof.google(idToken = token))
      errorMessage = ""
      adopt(result.player)
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      errorMessage = message(e)
    }
  }

  // MARK: - Signing out

  /// For an account not on Play Games: the device becomes a new guest.
  fun signOut() {
    Platform.scope.launch {
      try {
        backend.signOut()
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        errorMessage = message(e)
        return@launch
      }
      forget()
      backend.player?.let { adopt(it) }
    }
  }

  /// Deletes the account on the server, and forgets the player here.
  fun deleteAccount() {
    Platform.scope.launch {
      try {
        backend.deleteAccount()
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        errorMessage = message(e)
        return@launch
      }
      forget()
      backend.player?.let { adopt(it) }
    }
  }

  // MARK: - Helpers (not private, for `Account+PlayGames`)

  /// Signs in with `proof`, after the launch's sign-in, and adopts the answer.
  suspend fun signIn(proof: SignInProof) {
    launchSignIn?.join()
    try {
      adopt(backend.signIn(proof))
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      errorMessage = message(e)
    }
  }

  /// Takes what the server answered: a device that moved to another account forgets what the
  /// one before had earned here.
  fun adopt(result: SignInResult) {
    if (result.happened == SignInHappening.switched && isLoggedIn) forget()
    errorMessage = ""
    adopt(result.player)
    syncTurnNotifications()
  }

  fun adopt(player: ServerPlayer) {
    isLoggedIn = !player.isGuest
    providers = player.providers
    displayName = player.name
    countryState = player.country
    profileImageURL = player.photoURL
    elo = player.elo ?: Elo.start
    saveToDevice()
    keepGooglePicture()
    // A player who has chosen no flag starts with the device's. Not a guest, whose profile has
    // nowhere to change it.
    if (isLoggedIn && country.isEmpty() && deviceCountry != null) setCountry(deviceCountry)
  }

  /// Forgets the player on this device, and with `onSignOut`, what they earned here.
  fun forget() {
    isLoggedIn = false
    providers = emptySet()
    profileImageURL = null
    displayName = ""
    countryState = ""
    elo = Elo.start
    playGamesPlayer = null
    val keys = listOf(
      SettingsKey.isLoggedIn, SettingsKey.email, SettingsKey.displayName, SettingsKey.profileImageURL,
      SettingsKey.country, SettingsKey.eloScore, SettingsKey.gameCenterPlayerID, SettingsKey.avatar,
      SettingsKey.nearbyGooglePhoto, SettingsKey.nearbyGooglePhotoURL,
    )
    for (key in keys) defaults.removeObject(key)
    onSignOut()
  }

  private suspend fun signInOnLaunch() {
    try {
      adopt(backend.signIn(SignInProof.device))
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      // Offline: the profile kept on the device stands until the next launch.
      log("Signing in at launch failed: ${e.message}")
    }
  }

  private fun loadFromDevice() {
    displayName = defaults.string(SettingsKey.displayName) ?: ""
    profileImageURL = defaults.string(SettingsKey.profileImageURL)
    countryState = defaults.string(SettingsKey.country) ?: ""
    elo = if (defaults.has(forKey = SettingsKey.eloScore.rawValue)) defaults.integer(SettingsKey.eloScore) else Elo.start
  }

  private fun saveToDevice() {
    defaults.set(displayName, SettingsKey.displayName)
    defaults.set(country, SettingsKey.country)
    defaults.set(elo, SettingsKey.eloScore)
    defaults.set(profileImageURL, SettingsKey.profileImageURL)
  }

  /// Sends a change once the launch's sign-in is done.
  private fun change(request: suspend (AccountBackend) -> Unit) {
    Platform.scope.launch {
      launchSignIn?.join()
      try {
        request(backend)
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        log("Error updating the account: ${e.message}")
      }
    }
  }

  // MARK: - OnlinePlayer

  override val playerID: String? get() = backend.player?.id

  override suspend fun signedIn(): String? {
    launchSignIn?.join()
    return playerID
  }

  override val isGuest: Boolean get() = backend.player?.isGuest ?: !isLoggedIn

  override fun ratingChanged(to: Int) {
    elo = to
    defaults.set(to, SettingsKey.eloScore)
  }

  companion object {
    private fun message(error: Throwable): String = when (error) {
      is AccountError -> error.message
      is ServerError -> error.message ?: error.toString()
      else -> error.localizedMessage ?: error.toString()
    }

    private fun sha256(input: ByteArray): String =
      MessageDigest.getInstance("SHA-256").digest(input).joinToString("") { "%02x".format(it) }

    /// The Swift's `print`. A unit test has no log to write to, and nothing to read it.
    internal fun log(message: String) {
      try {
        Log.w("Account", message)
      } catch (_: RuntimeException) {
      }
    }
  }
}

/// The player on this device, as the Swift's environment object: `AppComposition` provides it.
val LocalAccount = staticCompositionLocalOf<Account> { error("No Account: wrap the view in composed(by:)") }
