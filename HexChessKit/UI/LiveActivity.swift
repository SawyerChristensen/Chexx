// What the app tells the Live Activity widget about an online game in progress, for the Lock Screen
// and the Dynamic Island. ActivityKit exists only on iOS.
#if os(iOS)
import ActivityKit
import Foundation

public struct GameLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var opponentName: String
        public var moveDescription: String
        public var lastUpdated: Date

        public init(opponentName: String, moveDescription: String, lastUpdated: Date) {
            self.opponentName = opponentName
            self.moveDescription = moveDescription
            self.lastUpdated = lastUpdated
        }
    }

    public var gameId: String

    public init(gameId: String) { self.gameId = gameId }
}
#endif
