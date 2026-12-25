package com.owlorchard.hexchess

//  SettingsKey.swift
//
//  The user-defaults keys were raw string literals spread across eight files. A typo in one of them
//  is silent: the setting reads back as its default and the one that was written is never read by
//  anything. These are the key *names*, in one place.

/// Every `UserDefaults` key the app keeps in its own defaults, under the iPhone's names. The five
/// settings the iPhone shares with its iMessage app (the theme, legal moves, coordinates, low
/// motion and sound effects) are `SharedSetting`s, kept in the same defaults here (Android has no
/// App Group).
///
/// A Kotlin enum's own `name` is the case's name, which is the key: `SettingsKey.cpuLevel.name`
/// reads as the Swift's does. `rawValue` is the same string.
enum class SettingsKey {

  // MARK: - Player preferences, surfaced in Settings

  backgroundMusicEnabled,
  playerTurnNotifEnabled,
  /// 2.0's: a notification each morning that the day's puzzle is ready (`PuzzleReminders`).
  dailyPuzzleReminderEnabled,
  /// 2.0's: the last day a reminder was planned for since they were turned on (`PuzzleReminders`).
  dailyPuzzleReminderLastDay,

  // MARK: - Remembered game choices

  /// The side the player takes against the CPU: "white" or "black", as 1.x wrote it.
  singlePlayerHumanColor,
  /// How hard the CPU plays. A `CPULevel` id from `HexChessEngine`.
  cpuLevel,
  /// Which game a new single-player or Pass & Play game is. A `Variant` id from `HexChessCore`.
  variant,
  /// Set the first time an online game is entered; gates the online onboarding.
  hasEnteredOnlineGame,
  /// The online game to offer "resume" for, cleared when that game ends.
  mostRecentGameId,
  /// 2.0's: the days in a row the daily puzzle was solved, and how today's went (`PuzzleStreak`).
  puzzleStreak,

  // MARK: - Cached account data

  /// The player's profile as the server last had it, so it can be shown before the server
  /// answers, and without a network. 1.x's names. Written by `Account`.
  isLoggedIn,
  email,
  displayName,
  profileImageURL,
  country,
  eloScore,
  /// The push token (FCM's here, APNs' on an iPhone), which the server sends online games'
  /// notifications to.
  deviceToken,
  /// 2.0's: the Game Center player (`teamPlayerID`) this device last signed in with. Here, the
  /// Play Games player.
  gameCenterPlayerID,
  /// 2.0's: the SHA-256 of the JPEG last put up as the player's photo, so that the same photo is
  /// not put up again at every launch.
  avatar,
  /// 2.0's: a Game Center player's photo, made small for games nearby (`NearbyPhoto`), and whose
  /// it is (`teamPlayerID`).
  nearbyPhoto,
  nearbyPhotoPlayerID,
  /// 2.0's: the picture of the Google account linked, made small for games nearby too, and the
  /// link it was made from (`Account.keepGooglePicture`).
  nearbyGooglePhoto,
  nearbyGooglePhotoURL,
  /// 2.0's: the server short of production that has had this device's 1.x sign-in. Never written
  /// here: there was no 1.x on Android.
  legacyClaimedServer;

  val rawValue: String get() = name

  companion object {
    val allCases: List<SettingsKey> get() = entries
    fun fromRaw(rawValue: String): SettingsKey? = entries.firstOrNull { it.name == rawValue }
  }
}

// `UserDefaults.standard.bool(for: .isLoggedIn)` is `UserDefaults.standard.bool(SettingsKey.isLoggedIn)`
// (the label is `for`, a word Kotlin keeps: pass the key by position).
fun UserDefaults.bool(`for`: SettingsKey): Boolean = bool(forKey = `for`.name)
fun UserDefaults.data(`for`: SettingsKey): ByteArray? = data(forKey = `for`.name)
fun UserDefaults.integer(`for`: SettingsKey): Int = integer(forKey = `for`.name)
fun UserDefaults.string(`for`: SettingsKey): String? = string(forKey = `for`.name)
fun UserDefaults.set(value: Any?, `for`: SettingsKey) = set(value, forKey = `for`.name)
fun UserDefaults.removeObject(`for`: SettingsKey) = removeObject(forKey = `for`.name)

/// A setting of the app's own, for a view to show and change, the Swift's
/// `@AppStorage(SettingsKey.cpuLevel.name) var level = "medium"`:
/// `var level by rememberSetting(SettingsKey.cpuLevel, default = "medium")`. Whatever reads it is
/// drawn again when it changes, wherever it was changed through here. (A `SharedSetting` has its
/// own `rememberSetting`, in `SharedSettings.kt`.)
@androidx.compose.runtime.Composable
fun rememberSetting(key: SettingsKey, default: Boolean): androidx.compose.runtime.MutableState<Boolean> = StoredSettings.bool(key, default)

@androidx.compose.runtime.Composable
fun rememberSetting(key: SettingsKey, default: String): androidx.compose.runtime.MutableState<String> = StoredSettings.string(key, default)

/// The app's own settings as snapshot state over `UserDefaults.standard`, one state a key, so that
/// every reader of a key is drawn again when it is set here. Not a store of its own: what it holds
/// is what `UserDefaults.standard` holds.
object StoredSettings {
  private val bools = mutableMapOf<SettingsKey, StoredValue<Boolean>>()
  private val strings = mutableMapOf<SettingsKey, StoredValue<String>>()

  fun bool(key: SettingsKey, default: Boolean): androidx.compose.runtime.MutableState<Boolean> = bools.getOrPut(key) {
    StoredValue(key, default) { defaults -> if (defaults.has(forKey = key.name)) defaults.bool(forKey = key.name) else null }
  }

  fun string(key: SettingsKey, default: String): androidx.compose.runtime.MutableState<String> = strings.getOrPut(key) {
    StoredValue(key, default) { defaults -> defaults.string(forKey = key.name) }
  }

  /// Reads every key again: after a test's reset, or anything else that wrote past this object.
  fun readAgain() {
    bools.values.forEach { it.readAgain() }
    strings.values.forEach { it.readAgain() }
  }
}

class StoredValue<T>(private val key: SettingsKey, private val default: T, private val read: (UserDefaults) -> T?) :
  androidx.compose.runtime.MutableState<T> {
  private val state = androidx.compose.runtime.mutableStateOf(stored())

  /// What is kept, or the default: never set, or no preferences to read (a `@Preview`).
  private fun stored(): T = try {
    read(UserDefaults.standard) ?: default
  } catch (_: Exception) {
    default
  }

  fun readAgain() {
    state.value = stored()
  }

  override var value: T
    get() = state.value
    set(value) {
      if (state.value == value) return
      state.value = value
      try {
        UserDefaults.standard.set(value, forKey = key.name)
      } catch (_: Exception) {
      }
    }

  override operator fun component1(): T = value
  override operator fun component2(): (T) -> Unit = { value = it }
}
