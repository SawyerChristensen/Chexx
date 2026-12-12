package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import kotlinx.coroutines.launch

/// The long-lived objects the app runs on, built once at launch and handed to the views. Nothing
/// else makes them, so there is one of each, and nothing reaches for a `.shared`.
///
/// This is the one place that chooses between the Hex Chess server and the in-memory stand-ins
/// (`docs/CLOUDFLARE_PLAN.md` §7.1). Offline (`AppEnvironment.isOffline`: under UI test, and in a
/// `@Preview`) nothing reaches a network. A Debug build launched with `-serverURL` plays on a
/// server on this Mac instead, even under `-uiTesting`.
// ANDROID: no Firebase (there was no 1.x on Android, so no old sign-in to bring over), no
// SharePlay and no Live Activity. Game Center is Play Games Services (`playGames`).
class AppComposition {
  val account: Account
  val achievements: AchievementManager
  /// The Swift's `gameCenter`.
  val playGames: PlayGamesManager
  val quickActions = QuickActionManager()
  val images: ImageCache
  val lobby: OnlineLobby
  /// Games with someone nearby, over Bluetooth.
  val nearby: NearbyLobby
  val gameServices: GameServices
  /// The game's short sounds, kept for the app's life: games, the puzzle and the menu's buttons
  /// all play on it, so no player is ever let go of (`SoundEffects`).
  val sounds: SoundEffects
  /// The knock of the menu's buttons (`MenuButton`).
  val menuPress: MenuPressFeedback

  init {
    val sounds = SoundEffects()
    this.sounds = sounds
    menuPress = MenuPressFeedback(knock = { sounds.play(SoundEffects.Sound.move) })
    // On the iPhone, what 1.x kept in the app's own defaults is brought over to the shared ones
    // here. On Android the two are one, and this does nothing.
    SharedSetting.bringOver(from = UserDefaults.standard, to = UserDefaults.appGroup)
    if (BuildConfig.DEBUG && Platform.isInstalled) {
      // Today's puzzle is to do again at every launch of a Debug build, the streak as it was
      // before it (Sawyer, December 2026): solved once, it opened solved for the rest of the day.
      val defaults = UserDefaults.standard
      defaults.puzzleStreak = defaults.puzzleStreak.forget(DailyPuzzles.day(`for` = System.currentTimeMillis() / 1000.0))
    }

    val accountBackend: AccountBackend
    val api: HexChessAPI?
    val local = AppEnvironment.localServerURL
    if (local != null) {
      AppEnvironment.prepareForUITestingIfNeeded()
      // Under test, each launch is a new device: nothing is kept on the emulator.
      val secret = if (AppEnvironment.isOffline) DeviceSecret.inMemory() else DeviceSecret.kept(DeviceSecretPreferences())
      api = HexChessAPI(base = local, secret = secret, client = HexChessAPI.client(version = BuildConfig.VERSION_NAME, build = "${BuildConfig.VERSION_CODE}"))
      accountBackend = WorkerAccountBackend(api = api)
    } else if (AppEnvironment.isOffline) {
      AppEnvironment.prepareForUITestingIfNeeded()
      api = null
      accountBackend = AppEnvironment.offlineAccountBackend()
    } else {
      api = HexChessAPI(
        base = AppEnvironment.serverURL, secret = DeviceSecret.kept(DeviceSecretPreferences()),
        client = HexChessAPI.client(version = BuildConfig.VERSION_NAME, build = "${BuildConfig.VERSION_CODE}"),
      )
      accountBackend = WorkerAccountBackend(api = api)
    }

    val images = ImageCache()
    this.images = images
    val isOnline = api != null && !AppEnvironment.isOffline
    // TODO(integration): `googleIDToken = GoogleSignInSheet::idToken` when online, once Google's
    // sign-in sheet has landed. Until then signing in with Google says it needs the internet.
    val account = Account(
      backend = accountBackend,
      deviceCountry = Country.ofDevice()?.code,
      // The same picture as the profile shows, from the same cache.
      smallPicture = if (isOnline) {
        { url -> images.load(url.sharperPicture)?.let { NearbyPhoto.jpeg(from = it) } }
      } else {
        { null }
      },
    )
    this.account = account
    val server: OnlineServer
    if (api != null) {
      server = WorkerServer(api = api)
    } else {
      val inMemory = InMemoryServer()
      if (AppEnvironment.contains(AppEnvironment.LaunchArgument.seedLeaderboard)) {
        AppEnvironment.seedLeaderboard(into = inMemory, you = accountBackend.player?.id)
      }
      if (AppEnvironment.contains(AppEnvironment.LaunchArgument.onlineOpponent)) {
        inMemory.putPlayer("ada", name = "Ada", country = "GB")
        inMemory.standIn = "ada"
      }
      server = inMemory.session { account.playerID?.let { Pair(it, account.isGuest) } }
    }
    val playGames = PlayGamesManager()
    this.playGames = playGames
    val achievements = AchievementManager(account = account, playGames = playGames)
    this.achievements = achievements
    account.onSignOut = { achievements.resetLocalAchievements() }
    playGames.onAuthenticated = { player ->
      Platform.scope.launch {
        // Whoever is in Play Games is the player: the server moves the account to them.
        if (account.adoptPlayGames(player, proof = { playGames.identityProof() })) {
          achievements.syncWithPlayGames()
        }
        if (account.isPlayGamesAccount) playGames.avatar()?.let { account.setAvatar(it) }
      }
      // Kept for games nearby. On its own, since it needs no server, and should not wait for
      // one that cannot be reached.
      Platform.scope.launch {
        val small = playGames.photo()?.let { NearbyPhoto.jpeg(from = it) } ?: return@launch
        account.keepNearbyPhoto(small, of = player)
      }
    }
    // A made-up player for a server on the Mac (`-devPlayer alice`), in place of Play Games.
    AppEnvironment.devPlayer?.let { name -> Platform.scope.launch { account.adoptDevPlayer(named = name) } }
    gameServices = GameServices(
      achievements = achievements,
      reviews = if (AppEnvironment.isOffline) NoReviewPrompts() else ReviewRequestManager(),
      sounds = sounds,
    )
    lobby = OnlineLobby(
      services = OnlineMatch.Services(
        server = server, player = account, achievements = achievements, lastGame = LastOnlineGame(defaults = UserDefaults.standard),
      ),
    )
    // An emulator has no Bluetooth: under UI test someone in memory is always looking.
    nearby = if (AppEnvironment.isOffline) NearbyLobby.pretend() else NearbyLobby.bluetooth(account = account)
  }

  /// What the settings' notification switches ask of the app (`SettingsView`).
  val settingsNotifications = object : SettingsNotifications {
    override fun turnNotificationsChanged(isOn: Boolean, granted: (Boolean) -> Unit) {
      // Off takes this device off the server's list; on puts it back.
      account.syncTurnNotifications()
      // Turning it on asks for the system's permission; refused, it goes back off.
      if (isOn) NotificationManager.requestAuthorization(granted)
    }

    override fun puzzleReminderChanged(isOn: Boolean, granted: (Boolean) -> Unit) {
      Platform.scope.launch { PuzzleReminders.refresh() }
      if (isOn) NotificationManager.requestAuthorization(granted)
    }
  }

  /// What the home screen asks of the online side to open a link or a notification's game
  /// (`HomeView`).
  val homeLinks = object : HomeLinks {
    override val profile: suspend (String) -> PlayerProfile? = { id -> lobby.profile(of = id) }
    override fun code(game: PlayingGame?): String? = (game?.setup as? GameSetup.online)?.match?.code
    override fun lastGameCode(): String? = lobby.lastGameCode
    override suspend fun becameActive() {
      if (!AppEnvironment.isOffline) PuzzleReminders.refresh()
    }
  }

  /// The menu's music, which the home screen starts and stops (`LocalHomeMusic`).
  val audio = AudioManager()
}

/// Hands the app's objects to `content` and everything it shows: the Swift's `composed(by:)`.
@Composable
fun Composed(by: AppComposition, content: @Composable () -> Unit) {
  val app = by
  CompositionLocalProvider(
    LocalAccount provides app.account,
    LocalAchievementManager provides app.achievements,
    LocalPlayGamesManager provides app.playGames,
    LocalQuickActionManager provides app.quickActions,
    LocalOnlineLobby provides app.lobby,
    LocalNearbyLobby provides app.nearby,
    LocalGameServices provides app.gameServices,
    LocalImageCache provides app.images,
    LocalMenuPressFeedback provides app.menuPress,
    LocalSettingsNotifications provides app.settingsNotifications,
    LocalHomeLinks provides app.homeLinks,
    LocalHomeMusic provides app.audio,
    // Followed once the window is made (`AppDelegate.launched`): what the home screen does each
    // time the app comes to the front, it does by this.
    LocalScenePhase provides ScenePhase.current,
    content = content,
  )
}
