import HexChessUI
import SwiftUI

/// What a game says of a player, at the right of their bar, where chess.com has the clock: lit for
/// the side to move, as chess.com lights the clock of the side whose time runs.
struct PlayerNote: View {
    enum Kind: Equatable {
        case none
        /// To move, on this device.
        case yourTurn
        /// To move, somewhere else: the CPU, or someone on another device.
        case thinking
        /// To move, and in check.
        case check
        /// Someone nearby, who has gone.
        case left
        /// They have offered a draw, which waits for the other player's answer.
        case drawOffered
        /// The game is over: "1", "½" or "0", and before it how the players ended it, if they
        /// did and the board did not.
        case score(String, won: Bool, how: Ending? = nil)
    }

    /// How a player ended a game away from the board.
    enum Ending: Equatable {
        /// They gave it up.
        case resigned
        /// They agreed a draw with the other.
        case drawAgreed
    }

    let kind: Kind

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        Group {
            switch kind {
            case .none:
                EmptyView()
            case .yourTurn:
                pill(Text("Your turn"), words: onAccent, fill: theme.accent)
            case .thinking:
                pill(thinking, words: theme.words(in: colorScheme), fill: track)
            case .check:
                pill(Text("Check!"), words: .white, fill: .red)
            case .left:
                aside(Text("Your opponent left"), lines: 2)
            case .drawOffered:
                pill(Text("Draw offered"), words: theme.words(in: colorScheme), fill: track)
            case .score(let score, let won, let how):
                HStack(spacing: 8) {
                    switch how {
                    case .resigned: aside(Text("Resigned"))
                    case .drawAgreed: aside(Text("Draw agreed"))
                    case nil: EmptyView()
                    }
                    pill(
                        Text(verbatim: score).monospacedDigit(), words: won ? onAccent : Color.primary,
                        fill: won ? theme.accent : track)
                }
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: kind)
        .accessibilityIdentifier(A11y.Game.status)
    }

    private static let height: CGFloat = 30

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

    /// Words with no pill round them: what has happened, where a pill says what is happening.
    private func aside(_ words: Text, lines: Int = 1) -> some View {
        words
            .font(.system(.footnote, design: .serif))
            .foregroundStyle(Color.secondary)
            .lineLimit(lines)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.trailing)
    }

    /// The words on a filled menu button: white, or in dark mode the background's own dark.
    private var onAccent: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }

    private var track: Color { MenuBackground.track(colorScheme, theme) }

    /// "Thinking", then one, two and three dots, over and over. Room is kept for all three, so the
    /// pill keeps its width as they come and go.
    private var thinking: some View {
        HStack(spacing: 0) {
            Text("Thinking")
            TimelineView(.periodic(from: .now, by: 0.3)) { timeline in
                let dots = Int(timeline.date.timeIntervalSinceReferenceDate / 0.3) % 4
                Text(verbatim: "...")
                    .hidden()
                    .overlay(alignment: .leading) {
                        Text(verbatim: String(repeating: ".", count: dots)).fixedSize()
                    }
            }
        }
    }
}
