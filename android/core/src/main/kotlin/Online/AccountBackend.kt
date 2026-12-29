package com.owlorchard.hexchess

import java.util.UUID
import kotlinx.serialization.Serializable

/// A way into an account, as the server names it (`docs/CLOUDFLARE_PLAN.md` §3.1). The device's own
/// secret and the 1.x Firebase sign-in are ways in too, but the server keeps those to itself.
enum class AccountProvider(val rawValue: String) {
  /// How iPhone players sign in from 2.0 on, where Game Center is on.
  gameCenter("gamecenter"),

  /// Kept for Android, which reaches the same account through it.
  google("google"),

  /// For a 1.x player without Game Center. The server takes it off an account that gets Game
  /// Center.
  apple("apple"),

  /// Android's Game Center.
  playGames("playgames"),

  /// A made-up player, which only a server on the Mac allows (`-devPlayer`). Counts as Game Center.
  dev("dev");

  companion object {
    fun fromRaw(rawValue: String): AccountProvider? = entries.firstOrNull { it.rawValue == rawValue }
  }
}

/// The player signed in on this device, as the server sees them (`GET /v1/me`).
@Serializable(with = ServerPlayerSerializer::class)
data class ServerPlayer(
  val id: String,
  val name: String = "",
  /// A region code such as "PL", or empty.
  val country: String = "",
  /// Null for a guest, who has no rating.
  val elo: Int? = null,
  /// The ways in the player knows of.
  val providers: Set<AccountProvider> = emptySet(),
  /// The version of their photo on the server, null without one.
  val avatar: String? = null,
  /// The Google account's picture, kept as a link: 1.x's, or the one linked since.
  val photoURL: String? = null,
  val achievements: Map<String, Boolean> = emptyMap(),
  val progress: AchievementProgress = AchievementProgress(),
  /// When the account was made, in seconds since 1970. Null when the server does not say.
  val created: Double? = null,
) {
  val isGuest: Boolean get() = elo == null
}

/// The achievements that count across games (`AchievementManager`), as the server keeps them.
@Serializable
data class AchievementProgress(
  val totalWins: Int? = null,
  val winningOpenings: List<String>? = null,
  /// The server's answer only: the wins each device has reported as its own (`WinTally`), by the
  /// tally's id. They are in `totalWins`.
  val tallies: Map<String, Int>? = null,
)

/// The games won on this device by the player signed in, which the server adds to those won on
/// their others. The id is made up, and a new one whenever the device starts counting again.
@Serializable
data class WinTally(
  val id: String,
  val wins: Int,
)

/// What the device sends the server to say who the player is (`POST /v1/session`).
sealed interface SignInProof {
  /// This device's secret alone: its guest, or whoever is signed in on it.
  data object device : SignInProof

  data class gameCenter(val proof: GameCenterProof) : SignInProof

  /// The identity token Apple handed the app, and the raw nonce whose SHA-256 the request carried.
  data class apple(val identityToken: String, val nonce: String) : SignInProof

  data class google(val idToken: String) : SignInProof

  // ANDROID: no case of the Swift's. Play Games is Android's Game Center, and this is what
  // `Account` sends where the iPhone sends Game Center's proof.
  /// The server auth code Play Games handed the app (`requestServerSideAccess`, asked with the
  /// game server's OAuth client id), which the server trades with Google for who the player is
  /// (`Backend/cloudflare/src/auth/playgames.ts`). Good for one use.
  data class playGames(val serverAuthCode: String) : SignInProof

  /// A made-up player, for a server on the Mac (`-devPlayer`).
  data class dev(val name: String) : SignInProof
}

/// GameKit's identity-verification signature, which the server checks against Apple's certificate.
/// An iPhone's alone; here so that the wire is whole.
data class GameCenterProof(
  val publicKeyURL: String,
  /// Base64.
  val signature: String,
  /// Base64.
  val salt: String,
  /// Milliseconds since 1970.
  val timestamp: Long,
  val teamPlayerID: String,
  val bundleID: String,
  /// The player's Game Center alias, which a Game Center account goes by.
  val displayName: String,
)

/// What a sign-in or a link did (`docs/CLOUDFLARE_PLAN.md` §3.4).
@Serializable
enum class SignInHappening(val rawValue: String) {
  /// Into the account the device was on already.
  signedIn("signedIn"),

  /// A new account.
  new("new"),

  /// The way in was added to the account here.
  linked("linked"),

  /// The device moved to another account.
  switched("switched"),

  /// Two accounts of one player's became one.
  merged("merged"),
}

/// What became of the 1.x Firebase sign-in sent with a sign-in (`docs/CLOUDFLARE_PLAN.md` §6.2).
/// Android sends none (there was no 1.x on Android), so the server says nothing of one.
@Serializable
enum class LegacyClaim(val rawValue: String) {
  /// The device is on the 1.x account now.
  claimed("claimed"),

  /// 1.x has nothing of this player's to bring.
  none("none"),

  /// Firestore could not be read just then.
  later("later"),
}

data class SignInResult(
  val player: ServerPlayer,
  val happened: SignInHappening,
  /// Only when the sign-in carried the 1.x sign-in: never, from Android.
  val legacy: LegacyClaim? = null,
)

/// Achievements to add to the server's (`POST /v1/me/achievements`). The server keeps the union
/// and the larger counts, and adds up the devices' tallies, so sending one twice is harmless.
@Serializable
data class AchievementReport(
  val unlocked: List<String>,
  val progress: AchievementProgress,
  val tally: WinTally? = null,
)

sealed class AccountError : Exception() {
  /// Apple or Google with no Hex Chess account: 2.0 makes no new accounts with either.
  data object noAccount : AccountError()

  /// Linking a second Game Center (or Play Games) player to one account.
  data object anotherPlayer : AccountError()

  /// The provider's or the server's own message, shown as it is.
  data class other(val text: String) : AccountError()

  /// What the profile screen shows.
  override val message: String
    get() = when (this) {
      // ANDROID: the iPhone's lines, in every language, with Play Games named where they name
      // Game Center (as the app's `LPlayGames`).
      noAccount -> L("No Hex Chess account signs in with that. Sign in to Game Center instead.").replace("Game Center", "Play Games")
      anotherPlayer -> L("This account already has another Game Center player.").replace("Game Center", "Play Games")
      is other -> text
    }
}

/// Who the server knows this device as, and the requests about them: the seam between `Account`
/// and the server.
///
/// `WorkerAccountBackend` is the live one. `OfflineAccountBackend` stands in under test.
interface AccountBackend {
  /// Null until the device has signed in, as a guest at least.
  val player: ServerPlayer?

  /// Signs the device in with `proof`. The server applies the rules for two accounts of one
  /// person's, and says what it did.
  suspend fun signIn(proof: SignInProof): SignInResult

  /// Adds a way in to the account signed in. One that leads to another account of the same
  /// person's folds the two into one.
  suspend fun link(proof: SignInProof): SignInResult

  /// The player as the server has them now.
  suspend fun refresh(): ServerPlayer

  suspend fun update(name: String?, country: String?)

  /// A JPEG, 64 KB at most.
  suspend fun setAvatar(jpeg: ByteArray)

  /// Answers with the progress the server keeps after it.
  suspend fun report(achievements: AchievementReport): AchievementProgress

  /// Settings ▸ Online Turn Notification, for this device's push token.
  suspend fun setDevice(token: String, turnNotifications: Boolean)

  /// Forgets this device's way into the account; the device is a new guest after.
  suspend fun signOut()

  /// Deletes the account on the server; the device is a new guest after.
  suspend fun deleteAccount()
}

/// No server: one player for the whole launch, kept in memory. What the app runs on under UI test
/// and while it hosts the unit tests, so that no test reaches a server.
class OfflineAccountBackend(
  /// A guest, unless a UI test asks for a player signed in already (`AppEnvironment`).
  player: ServerPlayer = ServerPlayer(id = newGuestID()),
) : AccountBackend {
  override var player: ServerPlayer? = player
    private set

  /// The devices told of, by token: whether each wants turn notifications.
  var devices: Map<String, Boolean> = emptyMap()
    private set

  override suspend fun signIn(proof: SignInProof): SignInResult {
    val player = player
    if (proof != SignInProof.device || player == null) throw offline
    return SignInResult(player = player, happened = SignInHappening.signedIn)
  }

  override suspend fun link(proof: SignInProof): SignInResult = throw offline

  override suspend fun refresh(): ServerPlayer = player ?: throw offline

  override suspend fun update(name: String?, country: String?) {
    if (name != null) player = player?.copy(name = name)
    if (country != null) player = player?.copy(country = country)
  }

  override suspend fun setAvatar(jpeg: ByteArray) {}

  override suspend fun report(achievements: AchievementReport): AchievementProgress {
    val player = player ?: throw offline
    val kept = player.progress.adding(achievements)
    this.player = player.copy(
      achievements = player.achievements + achievements.unlocked.associateWith { true },
      progress = kept,
    )
    return kept
  }

  override suspend fun setDevice(token: String, turnNotifications: Boolean) {
    devices = devices + (token to turnNotifications)
  }

  override suspend fun signOut() {
    player = ServerPlayer(id = newGuestID())
  }

  override suspend fun deleteAccount() {
    player = ServerPlayer(id = newGuestID())
  }

  companion object {
    private val offline get() = AccountError.other("Signing in needs the internet.")

    /// Shaped like the server's: 28 letters and digits.
    fun newGuestID(): String =
      UUID.randomUUID().toString().uppercase().filter { it.isLetter() }.take(8) +
        UUID.randomUUID().toString().filter { it.isDigit() }.take(20)
  }
}

/// What the server keeps after `report`: the wins its device had not told of yet added to the
/// others', or the larger count, and both sets of openings (`countingWins` in the server's
/// `src/accounts/model.ts`).
fun AchievementProgress.adding(report: AchievementReport): AchievementProgress {
  var merged = this
  val tally = report.tally
  if (tally != null) {
    val before = tallies?.get(tally.id) ?: 0
    if (tally.wins > before) {
      merged = merged.copy(
        totalWins = (totalWins ?: 0) + tally.wins - before,
        tallies = (tallies ?: emptyMap()) + (tally.id to tally.wins),
      )
    }
  }
  val wins = report.progress.totalWins
  if (wins != null && wins > (merged.totalWins ?: 0)) merged = merged.copy(totalWins = wins)
  val openings = (winningOpenings ?: emptyList()).toSet() + (report.progress.winningOpenings ?: emptyList())
  if (openings != (winningOpenings ?: emptyList()).toSet()) merged = merged.copy(winningOpenings = openings.sorted())
  return merged
}
