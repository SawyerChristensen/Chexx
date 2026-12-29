import HexChessUI
import SwiftUI

/// What a game says of a player, at the right of their bar, where chess.com has the clock: lit for
/// the side to move, as chess.com lights the clock of the side whose time runs. Beside a name too
/// long to fit whole with it, it is in the corner the board leaves empty next to the bar instead
/// (`PlayerBarLayout`).
///
/// Its room, which the bar lays out by, is kept for the notes that come and go with the moves, and
/// in the large panel for every note the game may come to show (`room`). A note wider than its room
/// takes what more the bar leaves it beside the name, and where that is too little says less: the
/// score without how the game ended, which the game-over card says, and a draw offered over two
/// lines. So nothing on the bar moves when a draw is offered or the game ends, and the board beside
/// the large panel does not either (Sawyer, December 2026: the board moved left at a resignation).
struct PlayerNote: View {
    enum Kind: Hashable {
        case none
        /// To move, on this device.
        case yourTurn
        /// To move, and it is the CPU, which thinks.
        case thinking
        /// To move, on another device: someone online or nearby, whose move this device waits
        /// for. They are not said to be thinking: they may have put the phone down (Sawyer,
        /// December 2026).
        case waiting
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
    enum Ending: Hashable {
        /// They gave it up.
        case resigned
        /// They agreed a draw with the other.
        case drawAgreed

        var words: Text {
            switch self {
            case .resigned: Text("Resigned")
            case .drawAgreed: Text("Draw agreed")
            }
        }
    }

    let kind: Kind
    /// What it says at each of the player's turns: `.yourTurn` for whoever plays on this device,
    /// `.thinking` for the CPU, `.waiting` for someone elsewhere. Room is kept for it, and for
    /// check.
    let turn: Kind
    /// What else it may come to say in this game, which the large panel keeps room for too: a
    /// resignation, a draw offered or agreed, a partner gone.
    var later: [Kind] = []

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement
    @ReducesMotion private var reducesMotion: Bool

    /// In the large panel, where the bar is larger.
    private var isLarge: Bool { arrangement == .panel }

    var body: some View {
        // The room for a turn's note is kept whether one shows or not, so that the name beside it
        // is the same at every move: it made room for "Your turn" and took it back, shrinking
        // and cut short, then whole again, at every move (Sawyer, December 2026).
        PlayerNoteLayout {
            room
            note
        }
    }

    private var note: some View {
        drawn(kind)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: kind)
            .accessibilityIdentifier(A11y.Game.status)
    }

    @ViewBuilder
    private func drawn(_ kind: Kind) -> some View {
        switch kind {
        case .none:
            EmptyView()
        case .yourTurn:
            pill(Text("Your turn"), words: onAccent, fill: theme.accent)
        case .thinking:
            waitingPill(Text("Thinking"))
        case .waiting:
            waitingPill(Text("Waiting"))
        case .check:
            pill(Text("Check!"), words: .white, fill: .red)
        case .left:
            aside(Text("Your opponent left"), lines: 2)
        case .drawOffered:
            ViewThatFits(in: .horizontal) {
                pill(Text("Draw offered"), words: theme.words(in: colorScheme), fill: track)
                aside(Text("Draw offered"), lines: 2)
            }
        case .score(let score, let won, let how):
            let scorePill = pill(
                Text(verbatim: score).monospacedDigit(), words: won ? onAccent : Color.primary,
                fill: won ? theme.accent : track)
            if let how {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        aside(how.words)
                        scorePill
                    }
                    scorePill
                        .accessibilityLabel(how.words)
                        .accessibilityValue(Text(verbatim: score))
                }
            } else {
                scorePill
            }
        }
    }

    /// The words with their dots coming and going, which VoiceOver hears as the words alone.
    private func waitingPill(_ words: Text) -> some View {
        pill(dotted(words), words: theme.words(in: colorScheme), fill: track)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words)
    }

    private var height: CGFloat { isLarge ? 36 : 30 }

    /// As wide as the widest note this player's bar keeps room for, and drawn nowhere: their turn
    /// and check, which come and go with the moves, and in the large panel whatever else the game
    /// may come to say (`later`). The panel is as wide as its bars (`BoardPageLayout`), so a note
    /// wider than its room widened it and moved the board. Elsewhere a draw offer, which is rare,
    /// and the score at the end take what room the name leaves them: kept for them there, in many
    /// languages the room would cut most names short.
    private var room: some View {
        ZStack {
            switch turn {
            case .thinking: pill(withDots(Text("Thinking")), words: .clear, fill: .clear)
            case .waiting: pill(withDots(Text("Waiting")), words: .clear, fill: .clear)
            default: pill(Text("Your turn"), words: .clear, fill: .clear)
            }
            pill(Text("Check!"), words: .clear, fill: .clear)
            if isLarge {
                ForEach(later, id: \.self, content: drawn)
            }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private func pill(_ words: some View, words color: Color, fill: Color) -> some View {
        words
            .font(.phone(isLarge ? .body : .subheadline, design: .serif, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, height / 2)
            .frame(minWidth: height * 1.5)
            .frame(height: height)
            .background(fill, in: HexagonEdgeRectangleShape())
    }

    /// Words with no pill round them: what has happened, where a pill says what is happening.
    private func aside(_ words: Text, lines: Int = 1) -> some View {
        words
            .font(.phone(isLarge ? .subheadline : .footnote, design: .serif))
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

    /// The words and all three dots, still: the room `dotted(_:)` takes.
    private func withDots(_ words: Text) -> some View {
        HStack(spacing: 0) { words; Text(verbatim: "...") }
    }

    /// The words, then one, two and three dots, over and over. Room is kept for all three, so the
    /// pill keeps its width as they come and go. With less motion, all three, still.
    private func dotted(_ words: Text) -> some View {
        HStack(spacing: 0) {
            words
            TimelineView(.periodic(from: .now, by: 0.3)) { timeline in
                let dots = reducesMotion ? 3 : Int(timeline.date.timeIntervalSinceReferenceDate / 0.3) % 4
                Text(verbatim: "...")
                    .hidden()
                    .overlay(alignment: .leading) {
                        Text(verbatim: String(repeating: ".", count: dots)).fixedSize()
                    }
            }
        }
    }
}

/// Lays out a `PlayerNote`, its room and then the note, at its trailing edge: asked how wide it
/// would be, as wide as its room, which the bar lays out by (`PlayerBarLayout`); offered more, as
/// wide as the note needs, up to what is offered, and never narrower than its room. There may be
/// no note (`.none` draws nothing, and is no subview at all), or two while one fades into the
/// next: the room is the same whatever there is (Sawyer, December 2026: sized by the note alone,
/// the bar was narrower at every other turn, and the board beside the Mac's panel moved with it).
private nonisolated struct PlayerNoteLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let room = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        else { return .zero }
        let offered = ProposedViewSize(width: proposal.width ?? room.width, height: nil)
        return subviews.dropFirst().reduce(room) { size, note in
            let fitted = note.sizeThatFits(offered)
            return CGSize(width: max(size.width, fitted.width), height: max(size.height, fitted.height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing,
                proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
