//
//  LiveActivityManager.swift
//  HexChess
//

import Foundation
import HexChessUI

/// What the Lock Screen and the Dynamic Island show of an online game in progress: the board,
/// whose turn it is, the last move, and at the end the result (`LiveGame`).
///
/// The app updates it while it runs. A locked phone soon puts the app to sleep, so the server
/// updates it too, by push: `pushToken` hears the activity's push token, and any new one, which
/// the server is sent (`OnlineServer.followLiveActivity`), and the server then sends it the board
/// after each of the opponent's moves (`Backend/cloudflare/src/push/live.ts`).
@MainActor
protocol LiveActivityReporting: AnyObject {
    /// `photo` is the opponent's, or nil for a stranger from Random Match.
    func start(gameID: String, showing game: LiveGame, photo: PlayerPhoto?,
               pushToken: @escaping @MainActor @Sendable (String) -> Void)
    func update(_ game: LiveGame)
    /// The game is over: the result stays on the Lock Screen for a while.
    func finish(_ game: LiveGame)
    /// Takes it away at once.
    func end()
}

/// Shows nothing: for the Mac, tests and UI tests.
final class NoLiveActivity: LiveActivityReporting {
    func start(gameID: String, showing game: LiveGame, photo: PlayerPhoto?,
               pushToken: @escaping @MainActor @Sendable (String) -> Void) {}
    func update(_ game: LiveGame) {}
    func finish(_ game: LiveGame) {}
    func end() {}
}

// ActivityKit exists only on iOS. The Mac gets `NoLiveActivity`.
#if os(iOS)
// `@preconcurrency` because ActivityKit is not annotated for strict concurrency in this SDK:
// `Activity` is not `Sendable`, yet `update` and `end` are nonisolated `async` methods on it, so
// calling them is "sending" the activity out of whatever region holds it — from the main actor, or
// from inside the actor below, or from anywhere else. There is no annotation on our side that
// resolves that; it is the import that needs to say the module predates the checking.
@preconcurrency import ActivityKit

/// An actor owns the activity handle. One per `LiveActivityManager`.
///
/// Phase 7 of REFACTOR_PLAN.md put the app target in the Swift 6 language mode with
/// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, and this one place was genuinely caught between
/// two errors. A `static var` holding the current activity is nonisolated global mutable state;
/// isolating it to the main actor instead makes `await activity.update(...)` send a non-`Sendable`
/// `Activity` into ActivityKit's own nonisolated async methods. Neither annotation is a fix.
///
/// So the handle never leaves one isolation domain: this actor requests it, updates it and ends
/// it, and the only things crossing the boundary are values: the game's id, a `LiveGame`, the
/// photo's bytes and the push token.
private actor LiveActivityStore {
    private var current: Activity<GameLiveActivityAttributes>?
    /// Hands the current activity's push tokens on, until it ends.
    private var tokens: Task<Void, Never>?
    /// The newest state, kept while a start waits for the opponent's photo, so that a move made
    /// meanwhile is not lost.
    private var latest: LiveGame?
    /// Goes up at every start and end, so that a start that waited for a photo can tell that the
    /// game it was for has since been ended or started again.
    private var generation = 0

    /// How long a finished game's result stays on the Lock Screen; the server's last push keeps it
    /// as long (`resultLasts` in `Backend/cloudflare/src/push/live.ts`).
    private static let resultLasts: TimeInterval = 15 * 60

    func start(
        gameId: String, showing game: LiveGame, theme: AppTheme, photo: @Sendable () async -> Data?,
        pushToken: @escaping @MainActor @Sendable (String) -> Void
    ) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await end()
        await endLeftovers()
        generation += 1
        let mine = generation
        latest = game
        let picture = await photo()
        guard generation == mine, let state = latest else { return }
        // A photo that makes the activity too large is left out rather than the whole activity.
        current = request(gameId: gameId, photo: picture, theme: theme, state: state)
            ?? (picture == nil ? nil : request(gameId: gameId, photo: nil, theme: theme, state: state))
        guard let activity = current else { return }
        tokens = Task { [self] in
            // In hex, as APNs names a device. A new one comes if the system changes it.
            for await token in activity.pushTokenUpdates {
                await pushToken(token.map { String(format: "%02x", $0) }.joined())
            }
        }
    }

    private func request(
        gameId: String, photo: Data?, theme: AppTheme, state: LiveGame
    ) -> Activity<GameLiveActivityAttributes>? {
        do {
            return try Activity.request(
                attributes: GameLiveActivityAttributes(gameId: gameId, opponentPhoto: photo, theme: theme),
                content: .init(state: state, staleDate: nil),
                pushType: .token
            )
        } catch {
            print("Failed to start live activity: \(error.localizedDescription)")
            return nil
        }
    }

    func update(_ game: LiveGame) async {
        latest = game
        guard let activity = current else { return }
        await activity.update(.init(state: game, staleDate: nil))
    }

    func finish(_ game: LiveGame) async {
        generation += 1
        latest = nil
        tokens?.cancel()
        guard let activity = current else { return }
        current = nil
        await activity.end(
            .init(state: game, staleDate: nil),
            dismissalPolicy: .after(Date().addingTimeInterval(Self.resultLasts)))
    }

    func end() async {
        generation += 1
        latest = nil
        tokens?.cancel()
        guard let activity = current else { return }
        current = nil
        await activity.end(nil, dismissalPolicy: .immediate)
    }

    /// Activities this store did not start: a game whose app was quit while it played, which
    /// would otherwise stay on the Lock Screen for hours, never changing, or a finished game's
    /// result once another game starts.
    func endLeftovers() async {
        for activity in Activity<GameLiveActivityAttributes>.activities where activity.id != current?.id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// The real thing, on an iPhone.
final class LiveActivityManager: LiveActivityReporting {
    private let store = LiveActivityStore()
    /// Where Settings ▸ Theme is kept.
    private let settings: UserDefaults

    /// Made at launch, when no game is open: whatever is still on the Lock Screen is left over.
    init(settings: UserDefaults = .appGroup) {
        self.settings = settings
        Task { [store] in await store.endLeftovers() }
    }

    func start(gameID: String, showing game: LiveGame, photo: PlayerPhoto?,
               pushToken: @escaping @MainActor @Sendable (String) -> Void) {
        // The theme chosen now, for the whole game: the widget cannot read the app's settings.
        let theme = AppTheme.chosen(in: settings)
        Task { [store] in
            await store.start(gameId: gameID, showing: game, theme: theme, photo: {
                guard let photo else { return nil }
                return await LiveActivityPhoto.thumbnail(of: photo)
            }, pushToken: pushToken)
        }
    }

    func update(_ game: LiveGame) {
        Task { [store] in await store.update(game) }
    }

    func finish(_ game: LiveGame) {
        Task { [store] in await store.finish(game) }
    }

    func end() {
        Task { [store] in await store.end() }
    }
}
#endif
