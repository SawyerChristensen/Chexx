//
//  LiveActivityManager.swift
//  HexChess
//

import Foundation
import HexChessUI

// Owns the ActivityKit lifecycle (start/update/end) for the current game's Live
// Activity. Callers just report game events; the widget extension that renders
// the activity's UI is wired up separately, and move-detection callers are wired
// up separately too.
//
// ActivityKit's `Activity`/`ActivityAuthorizationInfo` are unavailable on native
// macOS, so start/update/end are no-ops there — callers don't need their own
// platform checks.
#if os(iOS)
// `@preconcurrency` because ActivityKit is not annotated for strict concurrency in this SDK:
// `Activity` is not `Sendable`, yet `update` and `end` are nonisolated `async` methods on it, so
// calling them is "sending" the activity out of whatever region holds it — from the main actor, or
// from inside the actor below, or from anywhere else. There is no annotation on our side that
// resolves that; it is the import that needs to say the module predates the checking.
@preconcurrency import ActivityKit

/// An actor owns the activity handle.
///
/// Phase 7 of REFACTOR_PLAN.md put the app target in the Swift 6 language mode with
/// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, and this one place was genuinely caught between
/// two errors. A `static var` holding the current activity is nonisolated global mutable state;
/// isolating it to the main actor instead makes `await activity.update(...)` send a non-`Sendable`
/// `Activity` into ActivityKit's own nonisolated async methods. Neither annotation is a fix.
///
/// So the handle never leaves one isolation domain: this actor requests it, updates it and ends
/// it, and the only things crossing the boundary are strings.
private actor LiveActivityStore {
    static let shared = LiveActivityStore()

    private var current: Activity<GameLiveActivityAttributes>?

    func start(gameId: String, opponentName: String) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await end()

        let attributes = GameLiveActivityAttributes(gameId: gameId)
        let initialState = GameLiveActivityAttributes.ContentState(
            opponentName: opponentName,
            moveDescription: "Game started",
            lastUpdated: Date()
        )

        do {
            current = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: nil)
            )
        } catch {
            print("Failed to start live activity: \(error.localizedDescription)")
        }
    }

    func update(moveDescription: String) async {
        guard let activity = current else { return }
        let state = GameLiveActivityAttributes.ContentState(
            opponentName: activity.content.state.opponentName,
            moveDescription: moveDescription,
            lastUpdated: Date()
        )
        await activity.update(.init(state: state, staleDate: nil))
    }

    func end() async {
        guard let activity = current else { return }
        current = nil
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}

enum LiveActivityManager {
    static func start(gameId: String, opponentName: String) {
        Task { await LiveActivityStore.shared.start(gameId: gameId, opponentName: opponentName) }
    }

    static func update(moveDescription: String) {
        Task { await LiveActivityStore.shared.update(moveDescription: moveDescription) }
    }

    static func end() {
        Task { await LiveActivityStore.shared.end() }
    }
}
#else
enum LiveActivityManager {
    static func start(gameId: String, opponentName: String) {}
    static func update(moveDescription: String) {}
    static func end() {}
}
#endif
