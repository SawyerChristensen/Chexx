import SwiftUI

/// The game's moves down the panel beside the board (the app's `BoardPageArrangement.panel` and
/// `narrowPanel`, the iMessage app's `TableLayout.Form.beside`), one row per full move, as a desktop chess app lists them: the move's number, White's move and
/// Black's, under the game's name. A phone has them in a bar across the top instead
/// (`MoveHistoryStrip`), and this marks them as that does: the move the board shows on a filled
/// accent capsule, and a click or a tap on a move shows the board as it stood after it. In the
/// narrow panel (an iPhone Duo open) it is a size smaller, as the strip's words are. The newest move stays in sight, and
/// stepping through the game keeps the move shown in sight. It is only as tall as its moves, down
/// to as tall as it is given, and then scrolls (Sawyer, December 2026: as tall as the panel from
/// the first move, it was mostly empty).
public struct MoveList: View {
    private let title: Text
    private let moves: [String]
    private let shownPly: Int
    private let track: Color
    private let wordsOnAccent: Color
    private let isNarrow: Bool
    private let show: (Int) -> Void

    @Environment(\.appTheme) private var theme

    private var rowHeight: CGFloat { isNarrow ? 30 : 34 }
    /// The width of the moves' numbers, enough for three digits and the point.
    private var numberWidth: CGFloat { isNarrow ? 34 : 48 }
    private var margin: CGFloat { isNarrow ? 10 : 14 }
    /// Round a move, inside the capsule the one the board shows is on.
    private var capsulePadding: CGFloat { isNarrow ? 6 : 9 }
    private static let end = "end"

    /// - Parameters:
    ///   - track: The pale accent the list is drawn on.
    ///   - wordsOnAccent: The words on the move the board shows, which is filled with the accent.
    ///   - isNarrow: In the narrow panel: a size smaller.
    ///   - show: Shows the board after that many moves.
    public init(
        title: Text, moves: [String], shownPly: Int, track: Color, wordsOnAccent: Color,
        isNarrow: Bool = false, show: @escaping (Int) -> Void
    ) {
        self.title = title
        self.moves = moves
        self.shownPly = shownPly
        self.track = track
        self.wordsOnAccent = wordsOnAccent
        self.isNarrow = isNarrow
        self.show = show
    }

    private struct Pair {
        let number: Int
        let white: String
        let black: String?
    }

    private var pairs: [Pair] {
        stride(from: 0, to: moves.count, by: 2).map { i in
            Pair(number: i / 2 + 1, white: moves[i], black: i + 1 < moves.count ? moves[i + 1] : nil)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            title
                .font(.phone(.subheadline, design: .serif).smallCaps())
                .tracking(1)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, margin)
                .frame(maxWidth: .infinity)
                .frame(height: rowHeight + 8)
            Divider()
                .padding(.horizontal, margin)
            rows
        }
        .background(track, in: .rect(cornerRadius: 12, style: .continuous))
        // One element whose value is every move, as the strip is, so VoiceOver reads the game in
        // one go.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(moves.joined(separator: " "))
        .accessibilityIdentifier(A11y.Game.moveHistory)
    }

    private var rows: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(pairs, id: \.number) { pair in
                        row(pair)
                            .id(pair.number)
                    }
                    Color.clear
                        .frame(height: 6)
                        .id(Self.end)
                }
                .padding(.top, 6)
            }
            .frame(maxHeight: CGFloat(pairs.count) * rowHeight + 12)
            // A new row lengthens the list as it comes, rather than all at once.
            .animation(.smooth(duration: 0.25), value: pairs.count)
            // From the top while they fit, and opened at the newest once they do not: anchored at
            // the bottom, a few moves stood at the foot of the list.
            .onAppear { proxy.scrollTo(Self.end, anchor: .bottom) }
            .onChange(of: moves.count) {
                withAnimation { proxy.scrollTo(Self.end, anchor: .bottom) }
            }
            .onChange(of: shownPly) {
                withAnimation { showShownMove(proxy) }
            }
            // The panel changed height (a window resized, an iPhone Duo folded or unfolded): the
            // list kept its old place, and the newest move stood half out of sight under its foot.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                showShownMove(proxy)
            }
        }
    }

    /// The move the board shows in sight: the newest at the foot, an earlier one in the middle.
    private func showShownMove(_ proxy: ScrollViewProxy) {
        if shownPly >= moves.count {
            proxy.scrollTo(Self.end, anchor: .bottom)
        } else {
            proxy.scrollTo(max((shownPly + 1) / 2, 1), anchor: .center)
        }
    }

    private func row(_ pair: Pair) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: "\(pair.number).")
                .foregroundStyle(Color.secondary)
                .frame(width: numberWidth, alignment: .leading)
            move(pair.white, ply: pair.number * 2 - 1)
            Group {
                if let black = pair.black {
                    move(black, ply: pair.number * 2)
                } else {
                    Color.clear
                }
            }
        }
        .font(.phone(isNarrow ? .subheadline : .body, design: .serif).monospacedDigit())
        .padding(.horizontal, margin)
        .frame(height: rowHeight)
    }

    /// A move, which a click shows on the board, in a half of the row; the one the board shows on
    /// a filled accent capsule.
    private func move(_ notation: String, ply: Int) -> some View {
        let isShown = ply == shownPly
        return Text(verbatim: notation)
            .fontWeight(isShown ? .semibold : .regular)
            .foregroundStyle(isShown ? wordsOnAccent : Color.primary)
            .padding(.horizontal, capsulePadding)
            .padding(.vertical, 3)
            .background {
                if isShown {
                    Capsule().fill(theme.accent)
                }
            }
            .contentShape(.rect)
            .onTapGesture { show(ply) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
