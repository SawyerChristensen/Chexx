import HexChessCore
import HexChessUI
import SwiftUI

/// What a game says of a player, at the right of their bar: as the app's own bars say it.
enum MessagesSeatNote: Equatable {
    case none
    /// To move, on this device.
    case yourTurn
    /// To move, on the other person's device.
    case waiting
    /// To move, and in check.
    case check
    /// The game is over: "1", "½" or "0", and before it that this player gave the game up, if
    /// they did.
    case score(String, won: Bool, resigned: Bool = false)

    var isResignation: Bool {
        if case .score(_, _, resigned: true) = self { return true }
        return false
    }
}

/// One player of a game in Messages, in a bar against the board, as the app has them: the
/// opponent's over it and the player's under it. Their side's king, who they are, under that the
/// pieces they have taken and how far ahead they are, and at the right what the game says of them.
/// Messages tells an app nobody's name, so the two are "You" and "Opponent".
struct MessagesSeatBar: View {
    let side: Side
    /// This device's player, not the other person.
    let isPlayer: Bool
    let variant: Variant
    /// The pieces this side has taken, the least valuable first.
    let taken: [Piece]
    /// By how much this side is ahead on the board, if it is.
    let lead: Int?
    let note: MessagesSeatNote
    /// The opponent's bar leaves its king out at a table when they play White: the title's king
    /// stands there instead (`MessagesTitleKing`), having come down from beside the name. The
    /// player's own bar always draws its king.
    var drawsKing = true
    var height: CGFloat = 52
    /// In from the bar's edges: as far as the board's widest row; none in the panel beside a board,
    /// which has margins of its own.
    var inset: CGFloat = TableLayout.margin

    /// The flag under the player's bar is as wide (`MessagesControls`), and stands right under it.
    static let kingWidth: CGFloat = 52
    /// The king's picture is square, and as tall as the room it is given.
    static let kingSide = kingWidth * CGFloat(3).squareRoot() / 2
    /// How far over the bar's middle the king's picture is drawn. The middle of its weight is
    /// under the middle of the picture by this much for each point of its height: its cross is
    /// thin over a heavy crown (the app's `SeatPortrait`).
    static let kingRaise = kingSide * 0.067

    private var hasTaken: Bool { !taken.isEmpty || lead != nil }

    var body: some View {
        HStack(spacing: 10) {
            king
            VStack(alignment: .leading, spacing: 2) {
                Text(isPlayer ? "You" : "Opponent")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    // With the side the king beside it shows.
                    .accessibilityLabel(Text(verbatim: "\(spokenName), \(side.localizedName)"))
                if hasTaken {
                    TakenPieces(pieces: taken, lead: lead, variant: variant)
                        .transition(.opacity)
                }
            }
            // The name is level with the king until something is taken, then makes room.
            .animation(.easeInOut(duration: 0.25), value: hasTaken)
            // Before "Resigned", which goes unsaid where the two do not fit.
            .layoutPriority(note.isResignation ? 2 : 0)
            Spacer(minLength: 6)
            MessagesSeatNoteView(note: note)
                .layoutPriority(1)
        }
        .frame(height: height)
        .padding(.horizontal, inset)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.Game.playerBar(side))
    }

    private var spokenName: String {
        isPlayer
            ? NSLocalizedString("You", comment: "The player on this device")
            : NSLocalizedString("Opponent", comment: "The player on the other device")
    }

    private var king: some View {
        PieceImage(piece: Piece(side, .king), variant: variant)
            .modifier(PieceOutline(width: 1.2))
            .offset(y: -Self.kingRaise)
            .opacity(drawsKing ? 1 : 0)
            .frame(width: Self.kingWidth, height: Self.kingSide)
            .accessibilityHidden(true)
    }
}

/// A seat's note: a pill for what is happening, lit for the side to move.
struct MessagesSeatNoteView: View {
    let note: MessagesSeatNote

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    static let height: CGFloat = 30

    var body: some View {
        // A stack, which stays as what is in it comes and goes: in a `Group` each pill carried the
        // animation itself, and one that had just come had none, so they changed at once.
        ZStack(alignment: .trailing) {
            switch note {
            case .none:
                EmptyView()
            case .yourTurn:
                pill(Text("Your turn"), words: MessagesPage.wordsOnAccent(colorScheme), fill: theme.accent)
            case .waiting:
                pill(WaitingDots(), words: theme.words(in: colorScheme), fill: MessagesPage.track(colorScheme, theme))
            case .check:
                pill(Text("Check!"), words: .white, fill: .red)
            case .score(let score, let won, let resigned):
                HStack(spacing: 8) {
                    if resigned { resignation }
                    pill(
                        Text(verbatim: score).monospacedDigit(),
                        words: won ? MessagesPage.wordsOnAccent(colorScheme) : Color.primary,
                        fill: won ? theme.accent : MessagesPage.track(colorScheme, theme))
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: note)
        .accessibilityIdentifier(A11y.Game.status)
    }

    /// Words with no pill round them: what has happened, as the app's bars say it. The panel beside
    /// a board is too narrow for them in some languages: the score is there alone, as in the app,
    /// rather than the name cut short.
    private var resignation: some View {
        ViewThatFits(in: .horizontal) {
            Text("Resigned")
                .font(.system(.footnote, design: .serif))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
            Color.clear
                .frame(width: 0, height: 0)
                .accessibilityElement()
                .accessibilityLabel(Text("Resigned"))
        }
    }

    private func pill(_ words: some View, words color: Color, fill: Color) -> some View {
        words
            .font(.system(.subheadline, design: .serif).weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Self.height / 2)
            .frame(minWidth: Self.height * 1.5)
            .frame(height: Self.height)
            .background(fill, in: HexagonEdgeRectangleShape())
    }
}
