package com.owlorchard.hexchess

import java.io.File
import java.net.URI

/// How this process was launched, and what that changes.
///
/// In normal operation launching the app signs in to the Hex Chess server, signs in to Play Games,
/// registers for push, and reads and writes saved games in the app's files. None of that belongs
/// in a test: it needs a network, the results are not repeatable, and it would leave real saves
/// and a real guest account behind.
///
/// `-uiTesting` turns all of it off (`--ez uiTesting true` on the starting intent:
/// `LaunchArguments`). `AppComposition` reads `isOffline` once and builds in-memory stand-ins;
/// nothing else needs to ask.
object AppEnvironment {

  enum class LaunchArgument(val rawValue: String) {
    /// Offline mode: no server, no Play Games, no push, saves kept away from real ones.
    uiTesting("-uiTesting"),
    /// Remove anything a previous test run saved before this launch reads it.
    resetSavedGames("-uiTestingResetSavedGames"),
    /// Start the main menu with a resumable single-player game already on disk.
    seedSinglePlayerGame("-uiTestingSeedSinglePlayerGame"),
    /// Fill the in-memory server's leaderboard with made-up players, this device's among them.
    seedLeaderboard("-uiTestingSeedLeaderboard"),
    /// Someone joins every online game this device makes, a moment later: Ada, who never
    /// moves and accepts any draw offered her (`InMemoryServer.standIn`).
    onlineOpponent("-uiTestingOnlineOpponent"),
    /// Start signed in as a player who has moved to Game Center (here Play Games), with a few
    /// achievements.
    seedGameCenterProfile("-uiTestingSeedGameCenterProfile"),
    /// Start signed in as a 1.x player who has not: Google, and a name of their own choosing.
    seedLegacyProfile("-uiTestingSeedLegacyProfile"),
    /// Debug builds only: play on the server at this address, `--es serverURL
    /// http://10.0.2.2:8787/v1` for `npm run dev` in `Backend/cloudflare`, from an emulator. Under
    /// `-uiTesting` only an address on this Mac is taken.
    serverURL("-serverURL"),
    /// Debug builds only, with `-serverURL`: sign in as this made-up player in place of Play
    /// Games, which the local server allows (`--es devPlayer alice`).
    devPlayer("-devPlayer"),
    /// Opens with this link, as if it had been tapped: an invite (`GameLink`) or a finished
    /// game's (`SharedGame`). `AppLinks` reads it.
    invite("-invite"),
    // ANDROID: no `faceTimeCall`, `faceTimeJoin` (SharePlay) or `launchAnimation` (the launch
    // curtain): neither is on Android.
  }

  /// Whether this process was launched by the UI tests.
  val isUITesting: Boolean by lazy { contains(LaunchArgument.uiTesting) }

  /// No server, no Play Games, no push: under UI test, so that no test reaches the real server.
  /// `AppComposition` builds in-memory stand-ins instead; only `-serverURL` points a Debug build
  /// at a server on this Mac. A `@Preview` is offline too: it has no application.
  val isOffline: Boolean by lazy { isUITesting || !Platform.isInstalled }

  fun contains(argument: LaunchArgument): Boolean = LaunchArguments.contains(argument.rawValue)

  /// The word after `argument`, if it was given one.
  fun value(of: LaunchArgument): String? = LaunchArguments.argument(after = of.rawValue)

  /// The real server, the store's.
  const val productionServerURL = "https://hexchess.owlorchard.com/v1"

  /// The Hex Chess server. Staging, as the iPhone's builds until launch day (phase C6 of
  /// `docs/CLOUDFLARE_PLAN.md`), when a Release build's turns to production.
  /// The build setting `HEXCHESS_SERVER_URL` (app/build.gradle.kts) picks it, as the iPhone's
  /// `Info.plist` does.
  val serverURL: String get() = BuildConfig.HEXCHESS_SERVER_URL

  /// A server on this Mac, for a Debug build launched with `-serverURL`: then the app plays on
  /// it, under `-uiTesting` too. Nil otherwise.
  val localServerURL: String? by lazy {
    if (!BuildConfig.DEBUG) return@lazy null
    val address = value(of = LaunchArgument.serverURL) ?: return@lazy null
    val url = runCatching { URI(address) }.getOrNull() ?: return@lazy null
    val host = url.host ?: return@lazy null
    if (url.scheme !in listOf("http", "https")) return@lazy null
    // Under test nothing reaches a network, but the Mac itself: 10.0.2.2 is the Mac, from an emulator.
    if (isOffline && host !in listOf("127.0.0.1", "localhost", "::1", "[::1]", "10.0.2.2")) return@lazy null
    address
  }

  /// The made-up player a Debug build signs in as on a local server, in place of Play Games.
  val devPlayer: String? by lazy { if (localServerURL == null) null else value(of = LaunchArgument.devPlayer) }

  /// Where saved games are kept: the app's files, or under UI test a folder of its own there, so a
  /// test run can never read or overwrite a real player's saves.
  val documentsDirectory: File
    get() {
      val documents = Platform.context.filesDir
      if (!isUITesting) return documents
      return File(documents, "UITesting").also { it.mkdirs() }
    }

  /// Applies whatever launch state the tests asked for. Called once, at launch.
  ///
  /// Reset runs before seeding, since reset empties the directory the seed writes into.
  fun prepareForUITestingIfNeeded() {
    if (!isUITesting) return
    if (contains(LaunchArgument.resetSavedGames)) resetSavedState()
    if (contains(LaunchArgument.seedSinglePlayerGame)) seedResumableSinglePlayerGame()
  }

  private fun resetSavedState() {
    documentsDirectory.listFiles()?.forEach { it.deleteRecursively() }
    // Every key the app owns, and only those.
    for (key in SettingsKey.entries) UserDefaults.standard.removeObject(key)
    // The settings the iPhone shares with its iMessage app, kept in the same defaults here.
    for (setting in SharedSetting.entries) UserDefaults.standard.removeObject(forKey = setting.name)
    for (achievement in AchievementID.entries) UserDefaults.standard.removeObject(forKey = achievement.rawValue)
    StoredSettings.readAgain()
  }

  /// The account offline: a guest, or the signed-in player a test asked for.
  fun offlineAccountBackend(): OfflineAccountBackend {
    val isGameCenter = contains(LaunchArgument.seedGameCenterProfile)
    if (!isGameCenter && !contains(LaunchArgument.seedLegacyProfile)) return OfflineAccountBackend()
    val name = if (isGameCenter) "Robin" else "Robin the Rook"
    // On the device too, as a launch after signing in finds it, so the profile shows at once.
    UserDefaults.standard.set(true, SettingsKey.isLoggedIn)
    UserDefaults.standard.set(name, SettingsKey.displayName)
    UserDefaults.standard.set("CA", SettingsKey.country)
    UserDefaults.standard.set(1243, SettingsKey.eloScore)
    return OfflineAccountBackend(
      player = ServerPlayer(
        id = "profile", name = name, country = "CA", elo = 1243,
        providers = setOf(if (isGameCenter) AccountProvider.gameCenter else AccountProvider.google),
        achievements = mapOf("hexceptional_win" to true, "hex_machina" to true, "hexplorer" to true, "hexathon" to true),
      ),
    )
  }

  /// A game against the CPU at the opening position, so a test can resume one without playing
  /// first. Written before the menu looks for it.
  private fun seedResumableSinglePlayerGame() {
    val variant = Variant.glinski
    SavedGames(directory = documentsDirectory).save(
      SavedGame(
        variant = variant.id, rulesRevision = variant.rulesRevision, moves = emptyList(),
        opponent = SavedGame.Opponent.cpu(side = Side.black, level = CPULevel.medium.id),
        savedAt = System.currentTimeMillis() / 1000.0,
      ),
      to = SaveSlot.singlePlayer,
    )
  }

  /// Sixty made-up players, and this device's guest in 45th place: enough to scroll, with the
  /// player's own row out of sight below the first screenful on any device.
  // ANDROID: no made-up photos (the Swift draws an initial on a colour with `ImageRenderer`):
  // every seeded player shows the empty hexagon.
  fun seedLeaderboard(into: InMemoryServer, you: String?) {
    val server = into
    val names = listOf(
      "Magda", "hexmaster", "Tomás Ribeiro", "Yuki", "Anneke de Vries", "bishop_of_bree",
      "Leilani", "Oskar", "Priya Raman", "Matteo", "Chen Wei", "Ingrid", "Kwame",
      "Sofía Castillo", "Rafael", "Hannah", "Juhani", "Amélie", "Dmytro", "Seo-yeon", "Liam",
      "Zeynep", "Mateus", "Olivia", "Noah", "Fatima", "Erik", "Isabela", "Viktor", "Grace",
    )
    val countries = listOf(
      "PL", "US", "PT", "JP", "NL", "GB", "US", "SE", "IN", "IT", "CN", "NO", "GH", "MX", "BR",
      "DE", "FI", "FR", "UA", "KR", "IE", "TR", "", "AU", "CA", "MA", "DK", "AR", "CZ", "NZ",
    )
    for (rank in 0 until 60) {
      val name = names[rank % names.size] + (if (rank < names.size) "" else " ${rank / names.size + 1}")
      server.putPlayer("seed$rank", name = name, country = countries[(rank * 7) % countries.size], elo = 1980 - rank * 17)
    }
    if (you != null) server.putPlayer(you, name = "Robin", country = "CA", elo = 1980 - 44 * 17 + 1)
  }
}
