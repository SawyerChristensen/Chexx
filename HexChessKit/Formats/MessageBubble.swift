import HexChessCore

/// What a bubble in the conversation says, to the person looking at it.
///
/// Worked out from the bubble alone, without the ids of the two players, because Messages draws
/// each bubble separately: all that is known is whether the person looking sent it.
public enum MessageBubble: Hashable, Sendable {
    case invitation(isFromMe: Bool)
    /// It is `next`'s turn, which is the person looking's if `isMine`.
    case turn(next: Side, isMine: Bool)
    /// The person looking won if `isMine`.
    case won(by: Side, isMine: Bool)
    case drawn(Outcome)

    /// - Parameter isFromMe: the person looking sent this bubble.
    public init(_ link: MessageLink, isFromMe: Bool) {
        if link.isInvitation {
            self = .invitation(isFromMe: isFromMe)
            return
        }
        // The sender made the last move, or resigned, so a bubble from me is my side's.
        let mover = link.sender
        let outcome = MessageGame.game(in: link)?.outcome

        switch outcome {
        case let outcome? where outcome.winner == nil:
            self = .drawn(outcome)
        case let outcome?:
            let winner = outcome.winner!
            self = .won(by: winner, isMine: (winner == mover) == isFromMe)
        case nil where link.isOver:
            // The rules here see no ending, but the sender's did: 1.x's sometimes differ. Their
            // bubble says they won, as 1.x would read it.
            self = .won(by: mover, isMine: isFromMe)
        case nil:
            self = .turn(next: mover.opponent, isMine: !isFromMe)
        }
    }

    /// The side of the person looking at a bubble, as far as the bubble alone says: its sender
    /// made its last move. What the bubble's picture is drawn from.
    public static func viewer(of link: MessageLink, isFromMe: Bool) -> Side {
        isFromMe ? link.sender : link.sender.opponent
    }

    public var isGameOver: Bool {
        switch self {
        case .won, .drawn: true
        case .invitation, .turn: false
        }
    }
}
