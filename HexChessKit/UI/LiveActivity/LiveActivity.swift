// What the app tells the Live Activity widget about an online game in progress, for the Lock Screen
// and the Dynamic Island. ActivityKit exists only on iOS; what it carries, `LiveGame`, is drawn and
// tested on every platform.
#if os(iOS)
import ActivityKit
import Foundation

public struct GameLiveActivityAttributes: ActivityAttributes {
    /// The game after its latest move, sent again after every move.
    public typealias ContentState = LiveGame

    public var gameId: String
    /// The opponent's Game Center photo, a small JPEG: a widget cannot download it, and ActivityKit
    /// takes at most 4 KB. Nil for a stranger from Random Match, or a player without one.
    public var opponentPhoto: Data?
    /// The player's theme when the game started: the widget cannot read the app's settings. Nil in
    /// an activity started before themes, which is drawn in beige.
    public var theme: AppTheme?

    public init(gameId: String, opponentPhoto: Data? = nil, theme: AppTheme? = nil) {
        self.gameId = gameId
        self.opponentPhoto = opponentPhoto
        self.theme = theme
    }
}
#endif
