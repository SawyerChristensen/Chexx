import HexChessCore
import SwiftUI

/// The empty board. Drawn once, then only moved about as a picture.
struct BoardTiles: View {
    let board: BoardShape
    let layout: BoardLayout

    var body: some View {
        Canvas { context, _ in
            for (shade, color) in BoardTheme.tiles.enumerated() {
                let tiles = board.allCells.filter { board.shade(of: $0) == shade }
                let path = Path(tiles: tiles, in: layout)
                context.fill(path, with: .color(color))
                // Covers the hairline that smoothing leaves between two tiles.
                context.stroke(path, with: .color(color), lineWidth: 0.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Glowing tiles, breathing slowly unless motion is reduced.
struct BoardGlow: View {
    let tiles: [Cell]
    let color: Color
    let layout: BoardLayout
    let reducesMotion: Bool

    var body: some View {
        if !tiles.isEmpty {
            if reducesMotion {
                glow.opacity(0.8)
            } else {
                glow.phaseAnimator([0.8, 0.2]) { glow, opacity in
                    glow.opacity(opacity)
                } animation: { _ in .easeInOut(duration: 0.8) }
            }
        }
    }

    private var glow: some View {
        let width = layout.radius * 0.18
        let path = Path(tiles: tiles, in: layout, inset: width * 0.3)
        return ZStack {
            path.fill(color.opacity(0.3))
            path.stroke(color, lineWidth: width)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
