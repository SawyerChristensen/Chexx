import HexChessCore
import Observation
import SwiftUI

/// Where the finger is. Kept apart from the rest of the board's state so that moving a piece
/// redraws that piece and nothing else.
@Observable @MainActor
final class DragTracker {
    var location: CGPoint?
}

struct BoardPieces: View {
    let pieces: [PlacedPiece]
    let variant: Variant
    let layout: BoardLayout
    let lifted: Cell?
    let lastMovedTo: Cell?
    /// How far the board is turned, so the pieces can stay upright.
    let turn: Angle
    let drag: DragTracker
    let reducesMotion: Bool

    var body: some View {
        ZStack {
            ForEach(pieces) { placed in
                let isLifted = placed.cell == lifted
                BoardPiece(
                    image: PieceImage(piece: placed.piece, variant: variant),
                    size: layout.radius * BoardTheme.pieceScale,
                    home: layout.center(of: placed.cell),
                    isLifted: isLifted,
                    turn: turn,
                    drag: drag,
                    reducesMotion: reducesMotion
                )
                .zIndex(isLifted ? 2 : placed.cell == lastMovedTo ? 1 : 0)
                .transition(.opacity)
            }
        }
        // When what holds the board animates its size, the pieces glide with the tiles, which
        // are scaled to the board's frame of the moment (`BoardTiles`).
        .animation(reducesMotion ? nil : BoardTheme.slide, value: pieces)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BoardPiece: View {
    let image: PieceImage
    let size: CGFloat
    let home: CGPoint
    let isLifted: Bool
    let turn: Angle
    let drag: DragTracker
    let reducesMotion: Bool

    var body: some View {
        let drop = reducesMotion ? nil : BoardTheme.drop
        image
            .frame(width: size, height: size)
            .modifier(Wobble(isOn: isLifted && !reducesMotion))
            .scaleEffect(isLifted ? BoardTheme.liftedScale : 1)
            .animation(drop, value: isLifted)
            .rotationEffect(-turn)
            // Keeps pace with the board even when the piece is also being dropped.
            .animation(reducesMotion ? nil : BoardTheme.turn, value: turn)
            .position(isLifted ? drag.location ?? home : home)
            .animation(drop, value: isLifted)
    }
}

/// A picked-up piece trembles, in a game and on a Learn board (`LessonBoard`).
struct Wobble: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.phaseAnimator([-1.0, 1.0]) { piece, side in
                piece.rotationEffect(.radians(side * .pi / 64))
            } animation: { _ in .linear(duration: 0.1) }
        } else {
            content
        }
    }
}
