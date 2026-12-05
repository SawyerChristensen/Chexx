import SwiftUI
import HexChessUI

/// The moves so far, in a strip across a game under its top bar, one "1. f5 f6" entry per full
/// move, as chess.com has it: from the left, the newest marked. Once they fill the strip, the newest
/// stays at the right and the oldest are pushed off the left, fading out at that edge. Swiping right
/// brings them back.
struct MoveHistoryStrip: View {
    let moves: [String]

    /// The strip's width, and that of the moves in it.
    @State private var width: CGFloat = 0
    @State private var movesWidth: CGFloat = 0

    /// The moves no longer fit, and the oldest are off the left edge.
    private var overflows: Bool { movesWidth > width + 0.5 }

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

    var body: some View {
        let pairs = pairs
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Self.spacing) {
                    ForEach(pairs, id: \.number) { pair in
                        entry(pair, isLast: pair.number == pairs.count)
                    }
                    // The right margin, which the strip scrolls to: scrolled to the newest move
                    // instead, that would sit against the edge.
                    Color.clear
                        .frame(width: Self.margin - Self.spacing, height: 1)
                        .id(Self.end)
                }
                .padding(.leading, Self.margin)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { movesWidth = $0 }
                .frame(minWidth: width, alignment: .leading)
            }
            .defaultScrollAnchor(.trailing)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onChange(of: moves.count) {
                withAnimation { proxy.scrollTo(Self.end, anchor: .trailing) }
            }
        }
        .mask(fade)
        .font(.system(.body, design: .serif).monospacedDigit())
        .foregroundStyle(Color.primary)
        .frame(height: Self.height)
        // One element whose value is every move, so VoiceOver reads the game in one go and a UI
        // test can wait for a move without scrolling to it.
        .accessibilityElement(children: .ignore)
        .accessibilityValue(moves.joined(separator: " "))
        .accessibilityIdentifier(A11y.Game.moveHistory)
    }

    static let height: CGFloat = 34
    private static let spacing: CGFloat = 10
    /// As far in from the edges as the top bar's buttons over it.
    #if os(macOS)
    private static let margin: CGFloat = 20
    #else
    private static let margin: CGFloat = 16
    #endif
    private static let end = "end"

    /// Once the moves no longer fit: clear at the left edge, the moves there fading in over the
    /// first quarter.
    private var fade: some View {
        LinearGradient(
            stops: [
                .init(color: overflows ? .clear : .black, location: 0),
                .init(color: .black, location: 0.25),
            ],
            startPoint: .leading, endPoint: .trailing)
            .animation(.easeInOut, value: overflows)
    }

    private func entry(_ pair: Pair, isLast: Bool) -> some View {
        HStack(spacing: 2) {
            Text("\(pair.number).")
                .foregroundStyle(Color.secondary)
            move(pair.white, isNewest: isLast && pair.black == nil)
            if let black = pair.black {
                move(black, isNewest: isLast)
            }
        }
    }

    /// The newest move on a pale accent capsule, as the Play tab's rating is.
    private func move(_ notation: String, isNewest: Bool) -> some View {
        Text(verbatim: notation)
            .fontWeight(isNewest ? .semibold : .regular)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                if isNewest {
                    Capsule().fill(Color.accentColor.opacity(0.18))
                }
            }
    }
}
