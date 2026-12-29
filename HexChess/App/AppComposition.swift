import FirebaseCore
import Foundation
import HexChessFormats
import HexChessUI
import SwiftUI

/// The long-lived objects the app runs on, built once at launch and handed to the views. Nothing
/// else makes them, so there is one of each, and nothing reaches for a `.shared`.
///
/// This is the one place that chooses between the Hex Chess server and the in-memory stand-ins
/// (`docs/CLOUDFLARE_PLAN.md` §7.1). Offline (`AppEnvironment.isOffline`: under UI test, and while
/// the app hosts the unit tests) nothing reaches a network, and Firebase is never configured, so
/// nothing built here may reach `Auth.auth()`. A Debug build launched with `-serverURL` plays on a
/// server on this Mac instead, without Firebase, even under `-uiTesting`.
@MainActor
final class AppComposition {
    let account: Account
    let achievements: AchievementManager
    let gameCenter: GameCenterManager
    let quickActions = QuickActionManager()
    let images: ImageCache
    let lobby: OnlineLobby
    /// Games with someone nearby, over Bluetooth.
    let nearby: NearbyLobby
    /// Games with someone on a FaceTime call, over SharePlay.
    let sharePlay: SharePlayLobby
    let gameServices: GameServices
    /// The game's short sounds, kept for the app's life: games, the puzzle and the menu's buttons
    /// all play on it, so no player is ever let go of (`SoundEffects`).
    let sounds: SoundEffects
    /// The knock and tap of the menu's buttons (`MenuButtonPressStyle`).
    let menuPress: MenuPressFeedback

    init() {
        let sounds = SoundEffects()
        self.sounds = sounds
        menuPress = MenuPressFeedback(sounds: sounds)
        // What 1.x, and 2.0 before it shared them with the iMessage app, kept in the app's own
        // defaults: the theme, and what the board shows and plays. Before anything reads them.
        SharedSetting.bringOver(from: .standard, to: .appGroup)
        #if DEBUG
        // Today's puzzle is to do again at every launch of a Debug build, the streak as it was
        // before it (Sawyer, December 2026): solved once, it opened solved for the rest of the day.
        UserDefaults.standard.puzzleStreak.forget(DailyPuzzles.day(for: .now))
        #endif

        let accountBackend: any AccountBackend
        let api: HexChessAPI?
        let liveActivity: any LiveActivityReporting
        if let local = AppEnvironment.localServerURL {
            AppEnvironment.prepareForUITestingIfNeeded()
            // Under test, each launch is a new device: nothing is kept in the simulator's keychain.
            api = HexChessAPI(base: local, secret: AppEnvironment.isOffline ? .inMemory() : .keychain)
            accountBackend = WorkerAccountBackend(api: api!, legacy: NoLegacySession())
            liveActivity = NoLiveActivity()
        } else if AppEnvironment.isOffline {
            AppEnvironment.prepareForUITestingIfNeeded()
            api = nil
            accountBackend = AppEnvironment.offlineAccountBackend()
            liveActivity = NoLiveActivity()
        } else {
            // Only for the 1.x sign-in still on the device (`FirebaseLegacySession`).
            FirebaseApp.configure()
            api = HexChessAPI(base: AppEnvironment.serverURL)
            let legacy = ServerLegacySession(FirebaseLegacySession(), server: AppEnvironment.serverURL,
                                             defaults: .standard)
            accountBackend = WorkerAccountBackend(api: api!, legacy: legacy)
            #if os(iOS)
            liveActivity = LiveActivityManager()
            #else
            liveActivity = NoLiveActivity()
            #endif
        }

        // The country of the App Store, which decides the flags hidden here (`HiddenFlags`).
        if !AppEnvironment.isOffline {
            Task { await AppStoreRegion.update() }
        }

        let images = ImageCache()
        self.images = images
        let isOnline = api != nil && !AppEnvironment.isOffline
        account = Account(
            backend: accountBackend,
            deviceCountry: Country.ofDevice()?.code,
            googleIDToken: isOnline
                ? GoogleSignInSheet.idToken
                : { throw AccountError.other(String(localized: "Signing in needs the internet.")) },
            // The same picture as the profile shows, from the same cache.
            smallPicture: isOnline
                ? { url in await images.load(url.sharperPicture).flatMap(NearbyPhoto.jpeg(from:)) }
                : { _ in nil })
        let server: any OnlineServer
        if let api {
            server = WorkerServer(api: api)
        } else {
            let inMemory = InMemoryServer()
            if AppEnvironment.contains(.seedLeaderboard) {
                AppEnvironment.seedLeaderboard(into: inMemory, you: accountBackend.player?.id)
            }
            if AppEnvironment.contains(.onlineOpponent) {
                inMemory.putPlayer("ada", name: "Ada", country: "GB")
                inMemory.standIn = "ada"
            }
            server = inMemory.session { [weak account] in
                account?.playerID.map { ($0, account?.isGuest ?? true) }
            }
        }
        gameCenter = GameCenterManager()
        let cloud = AppEnvironment.isOffline ? nil : PlayerCloud()
        achievements = AchievementManager(
            account: account, gameCenter: gameCenter, cloud: cloud.map { WinsCloud(cloud: $0) })
        account.onSignOut = { [weak achievements] in achievements?.resetLocalAchievements() }
        gameCenter.onAuthenticated = { [weak account, weak achievements, weak gameCenter] player in
            Task {
                guard let account, let gameCenter else { return }
                // Whoever is in Game Center is the player: the server moves the account to them.
                if await account.adoptGameCenter(player, proof: gameCenter.identityProof) {
                    await achievements?.syncWithGameCenter()
                }
                // Now that they have somewhere to go: the games won in Messages since last time, and
                // on the player's other devices.
                achievements?.countWinsElsewhere()
                if account.isGameCenterAccount, let avatar = await gameCenter.avatar() {
                    account.setAvatar(avatar)
                }
            }
            // Kept for games nearby. On its own, since it needs no server, and should not wait for
            // one that cannot be reached.
            Task {
                guard let photo = await gameCenter?.photo(), let small = NearbyPhoto.jpeg(from: photo) else { return }
                account?.keepNearbyPhoto(small, of: player)
            }
        }
        gameCenter.onSignedOut = { [weak achievements] in achievements?.countWinsElsewhere() }
        if let name = AppEnvironment.devPlayer {
            Task { [account] in await account.adoptDevPlayer(named: name) }
        }
        gameServices = GameServices(
            achievements: achievements,
            reviews: AppEnvironment.isOffline ? NoReviewPrompts() : ReviewRequestManager(),
            sounds: sounds,
            history: AppEnvironment.history,
            historyCloud: cloud.map { HistoryCloud(AppEnvironment.history, cloud: $0) })
        lobby = OnlineLobby(services: OnlineMatch.Services(
            server: server,
            player: account,
            achievements: achievements,
            liveActivity: liveActivity,
            lastGame: LastOnlineGame(defaults: .standard)))
        // A simulator has no Bluetooth: under UI test someone in memory is always looking.
        nearby = AppEnvironment.isOffline ? .pretend() : .bluetooth(account: account)
        // Nor FaceTime. Listening from now, so that a launch from FaceTime's Join finds it.
        sharePlay = AppEnvironment.isOffline ? .pretend() : .faceTime(account: account)
    }
}

extension View {
    /// Hands the app's objects to this view and everything it shows.
    func composed(by app: AppComposition) -> some View {
        environmentObject(app.account)
            .environmentObject(app.achievements)
            .environmentObject(app.gameCenter)
            .environmentObject(app.quickActions)
            .environment(app.lobby)
            .environment(app.nearby)
            .environment(app.sharePlay)
            .environment(\.gameServices, app.gameServices)
            .environment(\.imageCache, app.images)
            .environment(\.menuPressFeedback, app.menuPress)
    }
}
