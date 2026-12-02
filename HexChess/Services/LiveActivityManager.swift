//
//  LiveActivityManager.swift
//  HexChess
//

import Foundation
import HexChessUI

/// What the Lock Screen and the Dynamic Island show of an online game in progress.
@MainActor
protocol LiveActivityReporting: AnyObject {
    func start(gameID: String, opponentName: String)
    func update(moveDescription: String)
    func end()
}

/// Shows nothing: for the Mac, tests and UI tests.
final class NoLiveActivity: LiveActivityReporting {
    func start(gameID: String, opponentName: String) {}
    func update(moveDescription: String) {}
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
/// it, and the only things crossing the boundary are strings.
private actor LiveActivityStore {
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

/// The real thing, on an iPhone.
final class LiveActivityManager: LiveActivityReporting {
    private let store = LiveActivityStore()

    func start(gameID: String, opponentName: String) {
        Task { [store] in await store.start(gameId: gameID, opponentName: opponentName) }
    }

    func update(moveDescription: String) {
        Task { [store] in await store.update(moveDescription: moveDescription) }
    }

    func end() {
        Task { [store] in await store.end() }
    }
}
#endif
