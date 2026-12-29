import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// A bubble in the conversation, for whoever is looking at it: the game it carries, the side they
/// see it from, and what it says to them.
///
/// Worked out from the bubble alone, as `MessageBubble` is: Messages draws each bubble separately,
/// and all that is known is whether the person looking sent it.
struct MessagesBubble {
    let state: MessageBubble
    let game: Game
    /// The side of whoever is looking, at the bottom of the picture.
    let side: Side

    /// Nil if the bubble is not a game anybody played.
    init?(_ link: MessageLink, isFromMe: Bool) {
        guard let game = MessageGame.game(in: link) else { return nil }
        self.game = game
        state = MessageBubble(link, isFromMe: isFromMe)
        side = MessageBubble.viewer(of: link, isFromMe: isFromMe)
    }

    /// What a bubble says under its picture.
    enum Caption: Equatable {
        /// The other person is to move: "Waiting for opponent" and its dots (`WaitingWords`).
        case waiting
        /// What happened and, after a dot, what that is to the person looking: "Pawn to e5 ·
        /// Your turn". Either may be all there is.
        case said(String, then: String?)
    }

    /// To whoever receives a move, the move and then what it leaves them with: their turn, or
    /// "Check!", or "Checkmate!". To whoever sent it, that they are waiting; the move is their
    /// own. At the end, how the game ended and who won it.
    var caption: Caption {
        switch state {
        case .invitation:
            return .said(NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text"), then: nil)
        case .turn(_, isMine: false):
            return .waiting
        case .turn(_, isMine: true):
            let left = game.position.isInCheck
                ? NSLocalizedString("Check!", comment: "iMessage bubble: the person looking is in check")
                : NSLocalizedString("Your turn", comment: "iMessage bubble: the person looking is to move")
            return .said(game.lastMoveLine ?? "", then: left)
        case .won(_, let isMine):
            // To the one who was mated the bubble is a move like any other, and what it did.
            if !isMine, case .checkmate = game.outcome, let move = game.lastMoveLine {
                return .said(move, then: NSLocalizedString("Checkmate!", comment: "iMessage bubble: the person looking was mated"))
            }
            // 1.x sometimes ends a game the rules here play on: then the move is all there is.
            let ending = game.outcome?.localizedEnding ?? game.lastMoveLine ?? ""
            let result = isMine
                ? NSLocalizedString("You won!", comment: "iMessage bubble: the person looking won")
                : NSLocalizedString("You lost", comment: "iMessage bubble: the person looking lost")
            return .said(ending, then: result)
        case .drawn(let outcome):
            return .said(outcome.resultText(in: game.variant), then: nil)
        }
    }

    /// The person looking won.
    var isWon: Bool {
        if case .won(_, isMine: true) = state { true } else { false }
    }

    /// Said by VoiceOver for the whole bubble.
    var spoken: String {
        switch caption {
        case .waiting:
            NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        case .said(let words, let then):
            [words, then].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
        }
    }
}

/// A bubble as this app draws it in the conversation (Messages' live layout): the board close up
/// on the move just made, which is played again a moment after the bubble appears, and under it a
/// bar with one line in its middle, as Decked Out's and Pocket Poker's bubbles have
/// (`CaptionTextView` there): "Bishop to a4 · Your turn" for the person to move, "Waiting for
/// opponent" and its dots for the person who made it. A tap opens the game.
struct MessagesBubbleView: View {
    let bubble: MessagesBubble
    let open: () -> Void

    @AppStorage(.lowMotionEnabled) private var lowMotion: Bool
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    static let pictureHeight: CGFloat = 150
    static let captionHeight: CGFloat = 40
    /// The bubble's height, whatever its width: Messages asks before the bubble is drawn.
    static let height = pictureHeight + captionHeight

    var body: some View {
        VStack(spacing: 0) {
            // A resignation is no move: its bubble's last move was played in the bubble before.
            BoardCloseUp(
                game: bubble.game, side: bubble.side,
                replaysLastMove: bubble.game.outcome?.isOnTheBoard != false, lowMotion: lowMotion)
                .frame(height: Self.pictureHeight)
            caption
        }
        // White, or black in dark mode, as the conversation behind it is: round the board the
        // bubble is the page (Sawyer, December 2026). The bar under it is a step off it.
        .background(colorScheme == .dark ? Color.black : Color.white)
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: bubble.spoken))
        .accessibilityInputLabels([Text("Hex Chess"), Text(verbatim: bubble.spoken)])
        .accessibilityAction(.default, open)
    }

    private var caption: some View {
        HStack(spacing: 7) {
            if bubble.isWon {
                Image(systemName: "crown.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(theme.accent)
            }
            switch bubble.caption {
            case .waiting:
                WaitingWords()
            case .said(let words, let then):
                said(words, then: then)
                    .lineLimit(1)
                    // A line too long even at its smallest loses the middle of the move, never what
                    // the move leaves the person looking with: in Japanese and Greek "Check!" was
                    // cut off (December 2026).
                    .truncationMode(.middle)
            }
        }
        .font(.system(.body, design: .serif).weight(.medium))
        .foregroundStyle(Color.primary)
        // Smaller than the menu's lines go: one line has to say a long language's capture and
        // what it leaves the person with.
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 12)
        // A little over the middle of the bar: the bubble's corners take the bottom of it.
        .padding(.top, 6)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .frame(height: Self.captionHeight)
        // Decked Out's bar's grey, a step off the page in either mode (Sawyer, December 2026).
        .background(Color(.secondarySystemBackground))
        // The bubble's height is fixed, so its one line is held to sizes that fit it.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// "Bishop to a4 · Your turn".
    private func said(_ words: String, then: String?) -> Text {
        guard let then, !then.isEmpty else { return Text(verbatim: words) }
        guard !words.isEmpty else { return Text(verbatim: then) }
        return Text(verbatim: words) + Text(verbatim: " · ").foregroundStyle(Color.secondary) + Text(verbatim: then)
    }
}
