import HexChessUI
import SwiftUI

/// What the iMessage app's window sits on: white, or in dark mode the system's own background, as
/// the conversation behind it has, whatever the theme. The app's own pages are the same.
enum MessagesPage {
    static func color(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(.systemBackground) : .white
    }

    /// What stands raised off the page, the game-over card: white, or in dark mode the dark grey
    /// iOS raises a sheet in (#1C1C1E), off the page's black, as the app's card has it.
    static func raised(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(.systemGray6) : .white
    }

    /// What a button stands on: the page, or the raised card (`messagesIsRaised`).
    static func color(_ colorScheme: ColorScheme, raised: Bool) -> Color {
        raised ? Self.raised(colorScheme) : color(colorScheme)
    }

    /// The pale accent under what is neither filled nor outlined: a waiting player's note.
    static func track(_ colorScheme: ColorScheme, _ theme: AppTheme) -> Color {
        theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.13)
    }

    /// The words on something filled with the accent: white, or in dark mode the page's own dark.
    static func wordsOnAccent(_ colorScheme: ColorScheme, raised: Bool = false) -> Color {
        colorScheme == .dark ? color(colorScheme, raised: raised) : .white
    }
}

extension EnvironmentValues {
    /// The buttons in here stand on the raised card (`MessagesPage.raised`), not the page.
    @Entry var messagesIsRaised = false
}

/// The words on one of the iMessage app's hexagon-ended buttons, as the app's menu has them: one
/// filled button is the thing to press, and any other is outlined. The words fill the button:
/// large, and scaled down only for a language whose words are long.
struct MessagesButtonLabel: View {
    enum Style {
        case filled, outlined
    }

    enum Size {
        /// In the keyboard's place, and on the game-over card.
        case regular
        /// At the window's full height.
        case large
        /// A second thing to do, under the menu's button in the keyboard's place: smaller than
        /// that button, and only as wide as its words (Sawyer, December 2026). It was 40 points
        /// tall with words of 18; Sawyer had it a bit bigger on 28 December 2026.
        case small

        // A little smaller than they were, and the lines under them larger: the button and
        // what goes with it are nearer one size (Sawyer, December 2026).
        var height: CGFloat {
            switch self {
            case .large: 62
            case .regular: 54
            case .small: 46
            }
        }

        var fontSize: CGFloat {
            switch self {
            case .large: 28
            // Larger beside the height than the other two's: at 24 points View Board was small in
            // its button (Sawyer, December 2026).
            case .regular: 28
            case .small: 22
            }
        }

        /// A button that fills the width offered. A small one is only as wide as its words, which
        /// stand as close to its pointed ends as the app's menu buttons' do: more room round them
        /// brought New Game against the board (Sawyer, December 2026).
        var fillsWidth: Bool { self != .small }
    }

    /// The widest a button gets: the app's menu buttons' width.
    static let maxWidth: CGFloat = 380

    let title: LocalizedStringKey
    var style: Style = .filled
    var size: Size = .regular
    /// Names the words, for a button that turns into another where it stands: when it changes, the
    /// new words blur in over the old ones blurring out, on the one shape (`messagesWordsReplace`).
    var wordsID: String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.messagesIsRaised) private var isRaised

    init(_ title: LocalizedStringKey, style: Style = .filled, size: Size = .regular, wordsID: String? = nil) {
        self.title = title
        self.style = style
        self.size = size
        self.wordsID = wordsID
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: size.fontSize, weight: .semibold, design: .serif))
                .lineLimit(1)
                // The longest, Spanish's Start Game, comes to two thirds beside the board.
                .minimumScaleFactor(0.5)
                .id(wordsID)
                .transition(.messagesWordsReplace)
        }
        .foregroundStyle(
            style == .filled ? MessagesPage.wordsOnAccent(colorScheme, raised: isRaised) : outlinedWords)
        // Clear of the pointed ends, which take a quarter of the height on each side.
        .padding(.horizontal, size.height / 4)
        .frame(maxWidth: size.fillsWidth ? .infinity : nil)
        .frame(height: size.height)
        .background { face }
        .contentShape(HexagonEdgeRectangleShape())
        // The words do not grow with the text size: held, a button shows them large.
        .accessibilityShowsLargeContentViewer { Text(title) }
    }

    /// An outlined button's words: the darkened accent, or in dark mode white inside the accent's
    /// outline, as the app's menu buttons have them (Sawyer, December 2026).
    private var outlinedWords: Color {
        colorScheme == .dark ? .white : theme.words(in: colorScheme)
    }

    @ViewBuilder
    private var face: some View {
        switch style {
        case .filled:
            HexagonEdgeRectangleShape().fill(theme.accent)
        case .outlined:
            HexagonEdgeRectangleShape()
                .fill(MessagesPage.color(colorScheme, raised: isRaised))
                .overlay(HexagonEdgeRectangleShape().stroke(theme.accent, lineWidth: 2).padding(1))
        }
    }
}

extension AnyTransition {
    /// Words that turn into others where they stand, as the app's menu buttons' do: the old words
    /// blur out as the new ones blur in, so that the place is never empty and never holds two
    /// things side by side.
    static var messagesWordsReplace: AnyTransition {
        .modifier(active: MessagesWordsBlur(isHidden: true), identity: MessagesWordsBlur(isHidden: false))
    }
}

private struct MessagesWordsBlur: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        content
            .blur(radius: isHidden ? 8 : 0)
            .opacity(isHidden ? 0 : 1)
    }
}

/// A button under a finger: a little smaller and fainter, and a tap as it goes off.
struct MessagesButtonPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in !isPressed }
    }
}

/// "Waiting for opponent" and its dots, which are typed one after another and then start again, as
/// Decked Out's and Pocket Poker's bubbles say it (their `CaptionTextView`): the other person is
/// to move. The words are in the middle of the line and stay there while the dots come and go:
/// the dots have their room after the words whether typed yet or not, and there is as much room
/// before the words.
struct WaitingWords: View {
    /// One in a bubble, whose height is fixed.
    var lineLimit = 1

    @ReducesMotion private var reducesMotion: Bool

    private static let beat = 0.6

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.beat)) { timeline in
            // With less motion the three dots, still.
            let dots = reducesMotion ? 3 : Int(timeline.date.timeIntervalSinceReferenceDate / Self.beat) % 4
            ViewThatFits(in: .horizontal) {
                balanced(dots)
                // A little too long: the words keep the middle, and the last dots are typed a
                // little past the edge.
                Overhanging {
                    balanced(dots)
                }
                // Too long for the line: the room before the words is theirs, on two lines if
                // there may be two.
                (Text("Waiting for opponent") + typed(dots))
                    .lineLimit(lineLimit)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Waiting for opponent"))
    }

    /// The words with the dots' room on both sides of them. Three pieces, not one line of text
    /// with clear dots in front: a dot sits closer to the W it comes before than to the t it comes
    /// after, and the words were a point and a half off the middle.
    private func balanced(_ dots: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            typed(0).hidden()
            Text("Waiting for opponent")
            typed(dots)
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// The dots typed so far, and clear, the room of those to come.
    private func typed(_ dots: Int) -> Text {
        Text(verbatim: String(repeating: ".", count: dots))
            + Text(verbatim: String(repeating: ".", count: 3 - dots)).foregroundStyle(.clear)
    }
}

/// A line that may be a little wider than its room, and is then drawn at its full size about
/// the middle, as far past one edge as past the other. `ViewThatFits` asks each choice how wide
/// it would like to be: this says a little less than it is, and so is chosen.
///
/// For `WaitingWords`, whose line starts and ends in the dots' room: what goes past the edges is
/// empty at one end and at the other a dot being typed, into the margin.
private struct Overhanging: Layout {
    /// How much of its width must fit: 8% of the line in all may be past the edges.
    private static let fitting: CGFloat = 0.92

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let line = subviews.first else { return .zero }
        var size = line.sizeThatFits(.unspecified)
        if let width = proposal.width {
            size.width = min(size.width, width)
        } else {
            size.width *= Self.fitting
        }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
    }
}

/// Three dots that light up one after another, as Messages shows someone typing: the other person
/// is to move. Where there is no room for the words (`WaitingWords`).
struct WaitingDots: View {
    var size: CGFloat = 6

    @ReducesMotion private var reducesMotion: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { timeline in
            let lit = reducesMotion ? -1 : Int(timeline.date.timeIntervalSinceReferenceDate / 0.3) % 4
            HStack(spacing: size * 0.6) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .frame(width: size, height: size)
                        .opacity(dot == lit ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.3), value: lit)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Waiting for opponent"))
    }
}
