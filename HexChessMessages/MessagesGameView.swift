import HexChessCore
import HexChessUI
import SwiftUI

/// A game in Messages: the board, "Check!" above it, and a badge while the other person thinks.
struct MessagesGameView: View {
    let model: MessagesGameModel
    /// Returns once Messages has finished moving its window, so the last move is not missed.
    let settled: () async -> Void

    static let background = Color(red: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255)

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Self.background.ignoresSafeArea()
                board(width: geometry.size.width)

                if model.shown.outcome == nil && model.shown.position.isInCheck {
                    Text("Check!")
                        .font(.system(.title, design: .serif).weight(.semibold))
                        .foregroundColor(.red)
                        .shadow(color: .red, radius: 5, x: 0, y: 0)
                        .padding(.bottom, geometry.size.height * 0.8)
                }
                if model.isWaitingForOpponent {
                    WaitingBadge().frame(maxWidth: geometry.size.width * 0.9)
                }
                if model.showsResult, let outcome = model.shown.outcome {
                    result(outcome).transition(.opacity)
                }
            }
        }
        .task {
            await settled()
            model.revealLastMove()
        }
    }

    /// As wide as 1.x's, which left a little of the background showing at each side.
    private func board(width: CGFloat) -> some View {
        BoardView(
            game: model.shown, orientation: model.side, movable: model.canMove ? [model.side] : [],
            onMove: model.play
        )
        .padding(.horizontal, width * 0.03)
    }

    private func result(_ outcome: Outcome) -> some View {
        MessagesGameOverWindow(
            winner: outcome.winnerName(in: model.shown.variant) ?? "", method: outcome.methodName,
            isDraw: model.shown.variant.winner(of: outcome) == nil,
            completion: { action in
                if action == "rematch" { model.rematch() }
            },
            close: { model.showsResult = false }
        )
    }
}

/// "Waiting for opponent", with dots that come and go, on a softly pulsing panel.
private struct WaitingBadge: View {
    @State private var panelOpacity = 0.8

    private let text = NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
    // "Waiting for opponent" is 20 characters in English and 10 of the 24 localizations are longer:
    // up to 34 in Bengali. So the badge's width is capped, and the text shrinks to fit within it.
    private let minimumScaleFactor: CGFloat = 0.5

    var body: some View {
        ZStack {
            // Invisible, and as wide as the text with all three dots, so the badge does not change
            // width as they come and go.
            label(text + "...").opacity(0)
            Color(white: 0.2)
                .cornerRadius(10)
                .opacity(panelOpacity)
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let dots = Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 4
                label(text + String(repeating: ".", count: dots)).foregroundColor(.white)
            }
        }
        .cornerRadius(10)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                panelOpacity = 0.65
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(.title3, design: .serif).weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(minimumScaleFactor)
            .padding()
    }
}
