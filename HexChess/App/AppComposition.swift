import FirebaseCore
import Foundation
import SwiftUI

/// The long-lived objects the app runs on, built once at launch and handed to the views. Nothing
/// else makes them, so there is one of each, and nothing reaches for a `.shared`.
///
/// This is the one place that chooses between Firebase and the in-memory stand-ins. Offline
/// (`AppEnvironment.isOffline`: under UI test, and while the app hosts the unit tests) Firebase is
/// never configured, so nothing built here may reach `Auth.auth()` or `Firestore.firestore()`.
@MainActor
final class AppComposition {
    let account: Account
    let achievements: AchievementManager
    let gameCenter: GameCenterManager
    let quickActions = QuickActionManager()
    let images = ImageCache()
    let lobby: OnlineLobby
    /// Games with someone nearby, over Bluetooth.
    let nearby: NearbyLobby
    let gameServices: GameServices

    init() {
        let accountBackend: any AccountBackend
        let server: any OnlineServer
        let liveActivity: any LiveActivityReporting
        if AppEnvironment.isOffline {
            AppEnvironment.prepareForUITestingIfNeeded()
            accountBackend = AppEnvironment.offlineAccountBackend()
            let inMemory = InMemoryServer()
            if AppEnvironment.contains(.seedLeaderboard) {
                AppEnvironment.seedLeaderboard(into: inMemory, you: accountBackend.user?.id)
            }
            server = inMemory
            liveActivity = NoLiveActivity()
        } else {
            FirebaseApp.configure()
            accountBackend = FirebaseAccountBackend()
            server = FirestoreServer()
            #if os(iOS)
            liveActivity = LiveActivityManager()
            #else
            liveActivity = NoLiveActivity()
            #endif
        }

        account = Account(backend: accountBackend)
        gameCenter = GameCenterManager()
        achievements = AchievementManager(account: account, gameCenter: gameCenter)
        account.onSignOut = { [weak achievements] in achievements?.resetLocalAchievements() }
        gameCenter.onAuthenticated = { [weak account, weak achievements, weak gameCenter] player in
            Task {
                // Whoever is in Game Center is the player: a 1.x account moves over to it here.
                if await account?.adoptGameCenter(player) == true {
                    await achievements?.syncWithGameCenter()
                }
                if account?.isGameCenterAccount == true, let avatar = await gameCenter?.avatar() {
                    account?.setAvatar(avatar)
                }
            }
        }
        gameServices = GameServices(achievements: achievements, reviews: ReviewRequestManager())
        lobby = OnlineLobby(services: OnlineMatch.Services(
            server: server,
            player: account,
            achievements: achievements,
            liveActivity: liveActivity,
            lastGame: LastOnlineGame(defaults: .standard)))
        // A simulator has no Bluetooth: under UI test someone in memory is always looking.
        nearby = AppEnvironment.isOffline ? .pretend() : .bluetooth(account: account)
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
            .environment(\.gameServices, app.gameServices)
            .environment(\.imageCache, app.images)
    }
}
