import HexChessCore

/// An iMessage game as the person holding this device sees it: the side they play, whether it is
/// their turn, and the bubble to send once they have moved.
///
/// Whoever sends the invitation plays Black. The invitation carries their id in the conversation,
/// and every bubble after it carries it on, so each device works out its own side by comparing that
/// id with its own. The other person plays White, and so moves first.
///
/// An invitation sent from the app (Host › iMessage) cannot carry an id: the app is not in the
/// conversation, and only the iMessage app is told the ids there. It carries `inviter` instead,
/// and each device works out its side from who sent the bubble: the sender of a bubble made its
/// last move, the invitation counting as Black's. 1.x, which compares ids, plays White on any
/// device that reads it, which is right, since a 1.x device can only be the one invited.
public struct MessageGame: Sendable {
    public private(set) var game: Game
    /// The side played on this device.
    public let side: Side
    public let blackPlayerID: String?

    /// Only Gliński's game fits in a bubble that 1.x can read.
    public static let variant = Variant.glinski

    /// - Parameters:
    ///   - viewerID: this device's id in the conversation.
    ///   - viewerSentIt: the bubble was sent from this device, or another of the same person's.
    ///
    /// The moves are trusted rather than checked, because the other person may be on 1.x, whose
    /// rules differ a little (bugs 2 and 6 in the 2.0 plan). Nil if a move starts from an empty tile
    /// or from the wrong side's piece: nobody played that game.
    public init?(_ link: MessageLink, viewerID: String, viewerSentIt: Bool) {
        guard let game = try? Game(Self.variant, trusting: link.moves) else { return nil }
        self.game = game
        blackPlayerID = link.blackPlayerID
        if link.blackPlayerID == Self.inviter {
            let mover: Side = link.moves.count.isMultiple(of: 2) ? .black : .white
            side = viewerSentIt ? mover : mover.opponent
        } else {
            side = viewerID == link.blackPlayerID ? .black : .white
        }
    }

    /// The bubble that starts a game. Its sender plays Black.
    public static func invitation(from senderID: String) -> MessageLink {
        MessageLink(moves: [], blackPlayerID: senderID)
    }

    /// Black's id in a game the app invited to, which knows no ids (see the type's comment). Not a
    /// UUID, so no device in a conversation has it.
    public static let inviter = "inviter"

    /// The bubble the app sends to start a game. Its sender plays Black.
    public static var invitationFromTheApp: MessageLink {
        MessageLink(moves: [], blackPlayerID: inviter)
    }

    public var isMyTurn: Bool { game.outcome == nil && game.sideToMove == side }

    /// The game ended in a win for this device's side.
    public var isWon: Bool { game.outcome?.winner == side }

    /// The game one move back, so that the last move can be shown being played.
    public var beforeLastMove: Game {
        let moves = game.moves.dropLast()
        // Every move in it was already played once to make `game`.
        return (try? Game(Self.variant, trusting: Array(moves))) ?? game
    }

    /// Plays a move made on this device. Nil, and nothing changes, unless it is this device's turn
    /// and the move is legal.
    public mutating func play(_ move: Move) -> [GameEvent]? {
        guard isMyTurn, let (next, events) = try? game.playing(move) else { return nil }
        game = next
        return events
    }

    /// The bubble that carries the game as it stands.
    ///
    /// `over` tells a friend on 1.x that the sender won, which is how 1.x words that bubble. So a
    /// draw leaves it off: 1.x has no way to show one, and never draws an iMessage game (bug 7), so
    /// for that friend the game simply goes on.
    public var link: MessageLink {
        MessageLink(moves: game.moves, blackPlayerID: blackPlayerID, isOver: game.outcome?.winner != nil)
    }
}
