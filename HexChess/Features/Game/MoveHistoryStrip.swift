import SwiftUI
import HexChessUI

/// The moves so far, in a bar across a game under its top bar, one "1. f5 f6" entry per full
/// move, as chess.com has it: from the left, the move on the board marked. Once they fill the bar,
/// the newest stays at the right and the oldest are pushed off the left, fading out at that edge.
/// Swiping right brings them back, and a tap on a move shows the board as it stood after it
/// (`GameController.show(ply:)`). Until the first move the bar has the game's name in it, which
/// fades out as that move arrives.
struct MoveHistoryStrip: View {
    /// What the empty bar says: the game's name.
    let title: Text
    let moves: [String]
    /// How many of the moves the board shows played: all of them, unless the player has stepped
    /// back.
    let shownPly: Int
    /// Shows the board after that many moves.
    let show: (Int) -> Void

    /// The bar's width, and that of the moves in it.
    @State private var width: CGFloat = 0
    @State private var movesWidth: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement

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
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Self.spacing) {
                    ForEach(pairs, id: \.number) { pair in
                        entry(pair)
                    }
                    // The right margin, which the bar scrolls to: scrolled to the newest move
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
            // Stepping through the game keeps the move shown in sight.
            .onChange(of: shownPly) {
                withAnimation {
                    if shownPly >= moves.count {
                        proxy.scrollTo(Self.end, anchor: .trailing)
                    } else {
                        proxy.scrollTo(max(shownPly, 1), anchor: .center)
                    }
                }
            }
        }
        .mask(fade)
        .font(.system(.subheadline, design: .serif).monospacedDigit())
        .foregroundStyle(Color.primary)
        .frame(height: Self.height)
        .overlay {
            if moves.isEmpty {
                title
                    .font(.system(.subheadline, design: .serif).smallCaps())
                    .tracking(1)
                    .foregroundStyle(Color.secondary)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: moves.isEmpty)
        .background(MenuBackground.track(colorScheme, theme))
        // Across the screen it runs edge to edge; in the column beside a board it is a panel.
        .clipShape(.rect(cornerRadius: arrangement == .column ? 10 : 0, style: .continuous))
        // One element whose value is every move, so VoiceOver reads the game in one go and a UI
        // test can wait for a move without scrolling to it.
        .accessibilityElement(children: .ignore)
        .accessibilityValue(moves.joined(separator: " "))
        .accessibilityIdentifier(A11y.Game.moveHistory)
    }

    static let height: CGFloat = 36
    private static let spacing: CGFloat = 8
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

    private func entry(_ pair: Pair) -> some View {
        HStack(spacing: 1) {
            Text(verbatim: "\(pair.number).")
                .foregroundStyle(Color.secondary)
                .padding(.trailing, 2)
            move(pair.white, ply: pair.number * 2 - 1)
            if let black = pair.black {
                move(black, ply: pair.number * 2)
            }
        }
    }

    /// A move, which a tap shows on the board; the one the board shows on a filled accent capsule,
    /// as chess.com marks it.
    private func move(_ notation: String, ply: Int) -> some View {
        let isShown = ply == shownPly
        return Text(verbatim: notation)
            .fontWeight(isShown ? .semibold : .regular)
            .foregroundStyle(isShown ? onAccent : Color.primary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background {
                if isShown {
                    Capsule().fill(theme.accent)
                }
            }
            .contentShape(.rect)
            .onTapGesture { show(ply) }
            .id(ply)
    }

    /// The words on a filled menu button: white, or in dark mode the background's own dark.
    private var onAccent: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }
}
