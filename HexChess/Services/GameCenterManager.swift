//
//  GameCenterManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 3/28/25.
//

import Foundation
import GameKit
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Game Center: signing in, achievements (and their artwork) and the player's photo. `AppComposition` builds the one
/// the app uses.
final class GameCenterManager: NSObject, ObservableObject {
    /// Told who is signed in each time GameKit says: at launch, and after the player changes in
    /// Settings. `AppComposition` moves the account to them.
    var onAuthenticated: (GameCenterPlayer) -> Void = { _ in }
    /// Told when GameKit says that nobody is.
    var onSignedOut: () -> Void = {}

    /// The view controller type GameKit uses to present its own UI —
    /// `UIViewController` on iOS/Catalyst, `NSViewController` on native macOS.
    #if canImport(UIKit)
    typealias PresentingViewController = UIViewController
    #elseif os(macOS)
    typealias PresentingViewController = NSViewController
    #endif

    private let localPlayer = GKLocalPlayer.local

    /// Set once `authenticateHandler` has fired at least once (success or failure). Used to
    /// distinguish "not authenticated yet because the async handshake is still in flight" (e.g.
    /// right after launch) from "not authenticated, and we already know that" — callers made
    /// while the handshake is still in flight get retried instead of permanently failing.
    private(set) var hasCompletedInitialAuthenticationAttempt = false
    /// Whether GameKit has said that nobody is signed in to Game Center on this device. False until
    /// it answers at launch, so that a player who is signed in is never asked to sign in.
    @Published private(set) var isSignedOut = false
    /// Game Center's artwork for the achievements this player has earned, by Game Center
    /// identifier, for the profile's list. Kept for the launch, so that the list asks only once.
    @Published private(set) var achievementBadges: [String: PlatformImage] = [:]
    private var pendingAuthenticationCallbacks: [() -> Void] = []
    /// What GameKit's sheets are shown over: the window's root, from `authenticateLocalPlayer`.
    private weak var presenter: PresentingViewController?
    /// The sign-in sheet GameKit offered at launch, kept for `signIn()`. GameKit offers it once:
    /// a player who closes it plays as a guest until they sign in, here or in Settings.
    private var signInSheet: PresentingViewController?
    /// Set when `signIn()` has no sheet to show: the profile then says where Game Center is.
    @Published var showsSignInHelp = false


    /// - Parameter presentingViewController: The view controller used to present the Game Center login screen if needed.
    func authenticateLocalPlayer(presentingViewController: PresentingViewController?) {
        // Offline mode: Game Center sign-in is a system handshake that can present its own UI
        // and fail in its own time, neither of which a UI test can rely on. Everything else in
        // this class already no-ops gracefully when the player isn't authenticated.
        if AppEnvironment.isOffline { return }

        presenter = presentingViewController
        // GameKit does not promise the main thread for this, so the handler hops there itself.
        localPlayer.authenticateHandler = { @Sendable [weak self] gcAuthVC, _ in
            Task { @MainActor in
                self?.finishAuthenticating(showing: gcAuthVC)
            }
        }
    }

    private func finishAuthenticating(showing gcAuthVC: PresentingViewController?) {
        if let gcAuthVC {
            signInSheet = gcAuthVC
            present(gcAuthVC)
        }
        if localPlayer.isAuthenticated { signInSheet = nil }
        isSignedOut = !localPlayer.isAuthenticated

        hasCompletedInitialAuthenticationAttempt = true
        let callbacks = pendingAuthenticationCallbacks
        pendingAuthenticationCallbacks.removeAll()
        callbacks.forEach { $0() }

        if localPlayer.isAuthenticated {
            onAuthenticated(GameCenterPlayer(id: localPlayer.teamPlayerID, alias: localPlayer.alias))
        } else {
            onSignedOut()
        }
    }
    
    /// The profile's "Sign In to Game Center": GameKit's own sheet, if it offered one this launch;
    /// else word of where to sign in (`showsSignInHelp`), since there is no other way in. A player
    /// signed in already, whose account did not move to Game Center (offline, say), gets another
    /// try at that instead.
    func signIn() {
        if localPlayer.isAuthenticated {
            onAuthenticated(GameCenterPlayer(id: localPlayer.teamPlayerID, alias: localPlayer.alias))
        } else if let signInSheet, signInSheet.presentingViewController == nil, presenter != nil {
            present(signInSheet)
        } else {
            showsSignInHelp = true
        }
    }

    private func present(_ sheet: PresentingViewController) {
        guard let presenter else { return }
        #if canImport(UIKit)
        presenter.present(sheet, animated: true, completion: nil)
        #elseif os(macOS)
        presenter.presentAsSheet(sheet)
        #endif
    }

    /// Report an achievement to Game Center.
    /// - Parameters:
    ///   - identifier: The Achievement ID you configured in App Store Connect.
    ///   - percent: The percentage complete of the achievement (100.0 for “complete”). (set to 100 by default)
    func reportAchievement(identifier: String, percent: Double = 100.0) {
        guard localPlayer.isAuthenticated else {
            //print("Game Center: Local player is not authenticated, cannot report achievement.")
            return
        }
        
        let achievement = GKAchievement(identifier: identifier)
        achievement.percentComplete = percent
        achievement.showsCompletionBanner = true
        
        // GameKit may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        GKAchievement.report([achievement]) { @Sendable error in
            if error != nil {
                //print("Error reporting achievement \(identifier): \(error.localizedDescription)")
            } else {
                //print("Successfully reported achievement \(identifier).")
            }
        }
    }
    
    /// Reports achievements earned before, without a banner: after an account moves to Game
    /// Center, so that it hears of what was earned under 1.x.
    func reportEarlierAchievements(identifiers: [String]) {
        guard localPlayer.isAuthenticated, !identifiers.isEmpty else { return }
        let achievements = identifiers.map { identifier in
            let achievement = GKAchievement(identifier: identifier)
            achievement.percentComplete = 100
            achievement.showsCompletionBanner = false
            return achievement
        }
        GKAchievement.report(achievements) { @Sendable error in
            if let error { print("Error reporting earlier achievements: \(error.localizedDescription)") }
        }
    }

    /// GameKit's signature that the player signed in is who they say, for the server to check
    /// against Apple's certificate (`docs/CLOUDFLARE_PLAN.md` §3.1). Fresh each time: the server
    /// takes one ten minutes old at most.
    func identityProof() async throws -> GameCenterProof {
        guard localPlayer.isAuthenticated else { throw AccountError.other("Game Center is signed out.") }
        let (keyURL, signature, salt, timestamp) = try await localPlayer.fetchItemsForIdentityVerificationSignature()
        return GameCenterProof(
            publicKeyURL: keyURL.absoluteString,
            signature: signature.base64EncodedString(),
            salt: salt.base64EncodedString(),
            timestamp: timestamp,
            teamPlayerID: localPlayer.teamPlayerID,
            bundleID: Bundle.main.bundleIdentifier ?? "",
            displayName: localPlayer.alias)
    }

    /// The player's Game Center photo. Nil without Game Center or a photo, or where it cannot be
    /// loaded, as it may not be with no internet.
    func photo() async -> PlatformImage? {
        guard localPlayer.isAuthenticated else { return nil }
        return try? await localPlayer.loadPhoto(for: .normal)
    }

    /// The player's Game Center photo as `Account.setAvatar` takes it: a JPEG 128 pixels square,
    /// small enough that the leaderboard can read a hundred. Nil without a photo.
    func avatar() async -> Data? {
        await photo()?.squareJPEG(side: 128, quality: 0.75)
    }

    /// Loads the Game Center profile image (if available)
    /// - Parameter completion: Called on the main actor with the image if successful, or nil on failure
    func loadGameCenterProfileImage(completion: @escaping @MainActor (PlatformImage?) -> Void) {
        guard localPlayer.isAuthenticated else {
            if !hasCompletedInitialAuthenticationAttempt {
                // The async authentication handshake (started at app launch) may still be in
                // flight — retry once it resolves instead of failing permanently.
                pendingAuthenticationCallbacks.append { [weak self] in
                    self?.loadGameCenterProfileImage(completion: completion)
                }
            } else {
                //print("Game Center: Local player not authenticated — can't load profile image.")
                completion(nil)
            }
            return
        }

        Task {
            completion(try? await GKLocalPlayer.local.loadPhoto(for: .normal))
        }
    }
    
    /// Opens Game Center over the app, as tapping its access point does: the Profile tab's button
    /// at the top left (`ProfileCornerButton`).
    func showGameCenter() {
        guard localPlayer.isAuthenticated else { return }
        // GameKit does not say which thread the handler runs on, and there is nothing to do there.
        GKAccessPoint.shared.trigger(handler: { @Sendable in })
    }

    /// Opens the player's own profile in Game Center, over the app, as tapping a player's picture
    /// does in Pocket Poker: the profile's hexagon (`ProfileHeader`).
    func showProfile() {
        guard localPlayer.isAuthenticated else { return }
        // GameKit does not say which thread the handler runs on, and there is nothing to do there.
        GKAccessPoint.shared.trigger(state: .localPlayerProfile) { @Sendable in }
    }

    /// Opens the player's achievements in Game Center, over the app.
    func showAchievements() {
        guard localPlayer.isAuthenticated else { return }
        // GameKit does not say which thread the handler runs on, and there is nothing to do there.
        GKAccessPoint.shared.trigger(state: .achievements) { @Sendable in }
    }

    /// Opens one achievement's own page in Game Center, over the app: its badge, what it takes and
    /// which friends have it, as a tap on one does in Pocket Poker. One not earned yet opens too.
    /// Before iOS 18 and macOS 15 GameKit opens no single one, so the whole list opens.
    func showAchievement(_ achievement: AchievementID) {
        guard localPlayer.isAuthenticated else { return }
        guard #available(iOS 18, macOS 15, *) else { return showAchievements() }
        // GameKit does not say which thread the handler runs on, and there is nothing to do there.
        GKAccessPoint.shared.trigger(achievementID: achievement.gameCenterIdentifier) { @Sendable in }
    }

    // MARK: - Achievement artwork

    /// Loads Game Center's artwork for the achievements given (Game Center identifiers, earned ones
    /// only: a locked one's picture is GameKit's small lock) that it has not loaded already, into
    /// `achievementBadges`.
    func loadAchievementBadges(for identifiers: [String]) async {
        let missing = Set(identifiers).subtracting(achievementBadges.keys)
        guard localPlayer.isAuthenticated, !missing.isEmpty else { return }
        let loaded = await Self.badges(for: missing)
        if !loaded.isEmpty { achievementBadges.merge(loaded) { $1 } }
    }

    /// Off the main thread: GameKit reads the pictures out of its cache on disk on whatever thread
    /// asks, and each is a 512-pixel PNG to decode.
    @concurrent
    nonisolated private static func badges(for identifiers: Set<String>) async -> [String: PlatformImage] {
        let descriptions: [GKAchievementDescription]
        do {
            descriptions = try await GKAchievementDescription.loadAchievementDescriptions()
        } catch {
            print("Error loading achievement descriptions: \(error.localizedDescription)")
            return [:]
        }
        var badges: [String: PlatformImage] = [:]
        for description in descriptions where identifiers.contains(description.identifier) {
            guard let image = try? await description.loadImage() else { continue }
            #if canImport(UIKit)
            badges[description.identifier] = await image.byPreparingForDisplay() ?? image
            #else
            badges[description.identifier] = image
            #endif
        }
        return badges
    }
}
