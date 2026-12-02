import SwiftUI
import HexChessUI

// One "1. f5 f6" entry per full move, following the latest move: scrolling sideways as a
// strip above the board in portrait, or down a column beside the board in landscape.
struct MoveHistoryStrip: View {
    let moves: [String]
    var axis: Axis = .horizontal

    private var pairs: [(number: Int, white: String, black: String?)] {
        stride(from: 0, to: moves.count, by: 2).map { i in
            (i / 2 + 1, moves[i], i + 1 < moves.count ? moves[i + 1] : nil)
        }
    }

    private func row(_ pair: (number: Int, white: String, black: String?)) -> some View {
        HStack(spacing: 5) {
            Text("\(pair.number).")
                .foregroundColor(.gray)
            Text(pair.white)
            if let black = pair.black {
                Text(black)
            }
        }
        .id(pair.number)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(axis == .horizontal ? .horizontal : .vertical, showsIndicators: false) {
                if axis == .horizontal {
                    HStack(spacing: 14) {
                        ForEach(pairs, id: \.number) { row($0) }
                    }
                    .padding(.horizontal, 16)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(pairs, id: \.number) { row($0) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
            }
            .onChange(of: moves.count) {
                if let last = pairs.last {
                    withAnimation { proxy.scrollTo(last.number, anchor: axis == .horizontal ? .trailing : .bottom) }
                }
            }
        }
        .font(.system(.callout, design: .serif).monospacedDigit())
        .foregroundColor(.white)
        .frame(height: axis == .horizontal ? 30 : nil)
        // One element whose value is every move, so VoiceOver reads the game in one go and a UI
        // test can wait for a move without scrolling to it.
        .accessibilityElement(children: .ignore)
        .accessibilityValue(moves.joined(separator: " "))
        .accessibilityIdentifier(A11y.Game.moveHistory)
    }
}
