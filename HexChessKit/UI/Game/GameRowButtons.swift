import SwiftUI

/// Back to the start of the game, a move back, a move on, and on to the newest move, as
/// chess.com's ‹ and › step through a game: four buttons on one track, in the row under the
/// player's bar. On a keyboard, the left and right arrows. What they show is the caller's to keep:
/// a board that shows an earlier move takes none.
public struct MoveSteps: View {
    private let shownPly: Int
    private let count: Int
    private let track: Color
    private let show: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    /// The height of the row under a player's bar, and of every button in it.
    public static let height: CGFloat = 44

    /// - Parameters:
    ///   - shownPly: How many moves the board shows played.
    ///   - count: How many have been played.
    ///   - track: The pale accent the buttons stand on.
    ///   - show: Shows the board after that many moves.
    public init(shownPly: Int, count: Int, track: Color, show: @escaping (Int) -> Void) {
        self.shownPly = shownPly
        self.count = count
        self.track = track
        self.show = show
    }

    public var body: some View {
        HStack(spacing: 0) {
            step("backward.end.fill", "First move", A11y.Game.firstMove, isOn: shownPly > 0) {
                show(0)
            }
            step("chevron.left", "Previous move", A11y.Game.previousMove, isOn: shownPly > 0) {
                show(shownPly - 1)
            }
            .keyboardShortcut(.leftArrow, modifiers: [])
            step("chevron.right", "Next move", A11y.Game.nextMove, isOn: shownPly < count) {
                show(shownPly + 1)
            }
            .keyboardShortcut(.rightArrow, modifiers: [])
            step("forward.end.fill", "Latest move", A11y.Game.newestMove, isOn: shownPly < count) {
                show(count)
            }
        }
        .background(track, in: HexagonEdgeRectangleShape())
    }

    private func step(
        _ symbol: String, _ label: LocalizedStringKey, _ identifier: String, isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                // Right to left, back is to the right and points there, as on chess.com and
                // Lichess in Arabic; these symbols do not turn by themselves.
                .flipsForRightToLeftLayoutDirection(true)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.words(in: colorScheme))
                .opacity(isOn ? 1 : 0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        // From this package's own strings: `Bundle.main` would be the extension's under iMessage.
        .accessibilityLabel(Text(label, bundle: .module))
        // The symbols do not grow with the text size: held, one shows large, with its name.
        .accessibilityShowsLargeContentViewer {
            Label { Text(label, bundle: .module) } icon: { Image(systemName: symbol) }
        }
        .accessibilityIdentifier(identifier)
    }
}

/// One of the buttons before the steps, in the same row: what a game lets its players do to it
/// besides move, such as the flag that gives it up. A hexagon of its own, as wide as the picture
/// in the bar over it, so that the first stands right under that.
public struct GameRowHexagon<Symbol: View>: View {
    private let label: Text
    private let identifier: String
    private let width: CGFloat
    private let isOn: Bool
    private let isLit: Bool
    private let track: Color
    private let wordsOnAccent: Color
    private let action: () -> Void
    private let symbol: Symbol

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    /// - Parameters:
    ///   - label: What VoiceOver calls it.
    ///   - isLit: Filled with the accent: something waits to be answered here.
    public init(
        _ label: Text, identifier: String, width: CGFloat, isOn: Bool, isLit: Bool = false,
        track: Color, wordsOnAccent: Color, action: @escaping () -> Void,
        @ViewBuilder symbol: () -> Symbol
    ) {
        self.label = label
        self.identifier = identifier
        self.width = width
        self.isOn = isOn
        self.isLit = isLit
        self.track = track
        self.wordsOnAccent = wordsOnAccent
        self.action = action
        self.symbol = symbol()
    }

    public var body: some View {
        Button(action: action) {
            symbol
                .foregroundStyle(isLit ? wordsOnAccent : theme.words(in: colorScheme))
                .opacity(isOn ? 1 : 0.3)
                .frame(width: width, height: MoveSteps.height)
                .background(isLit ? theme.accent : track, in: HexagonEdgeRectangleShape())
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: isLit)
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer {
            symbol
            label
        }
        .accessibilityIdentifier(identifier)
    }
}

/// One of the two answers the row turns into when a button in it asks "sure?": Cancel beside
/// Resign. They share the row's width.
public struct GameRowAnswer: View {
    private let title: Text
    private let identifier: String
    private let fill: Color
    private let words: Color
    private let action: () -> Void

    public init(_ title: Text, identifier: String, fill: Color, words: Color, action: @escaping () -> Void) {
        self.title = title
        self.identifier = identifier
        self.fill = fill
        self.words = words
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            title
                .font(.phone(.headline, design: .serif))
                .foregroundStyle(words)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, MoveSteps.height / 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(fill, in: HexagonEdgeRectangleShape())
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
        .accessibilityIdentifier(identifier)
    }
}
