import HexChessCore
import SwiftUI

/// The empty board. Drawn once, then only moved about as a picture, until the theme changes.
struct BoardTiles: View {
    let board: BoardShape
    let layout: BoardLayout

    @Environment(\.appTheme) private var theme

    var body: some View {
        Canvas { context, size in
            // `layout` is the board at the size it is going to; while its frame glides there (a
            // page changing arrangement), the canvas is the size of the moment, and cuts off what
            // goes past its edges. Scaled to it, the tiles grow and shrink with the frame, as the
            // pieces glide with it. At rest the scale is one.
            if layout.size.width > 0, layout.size.height > 0 {
                context.scaleBy(x: size.width / layout.size.width, y: size.height / layout.size.height)
            }
            for (shade, color) in theme.tiles.enumerated() {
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

/// Tiles tinted flat, under the pieces: where the last move left and where it went. Still, unlike a
/// glow, and never animated: the move's own piece slides, the tint is simply there.
struct BoardTint: View {
    let tiles: [Cell]
    let color: Color
    let layout: BoardLayout

    var body: some View {
        ScaledToFrame(path: Path(tiles: tiles, in: layout), size: layout.size)
            .fill(color)
            .animation(nil, value: tiles)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A line just inside each tile's edge, for whoever cannot tell the board's colours apart
/// (Differentiate Without Color): thin, or thick and broken. Dark, which every shade of tile
/// shows in every theme.
struct BoardOutline: View {
    let tiles: [Cell]
    let layout: BoardLayout
    var isBroken = false

    var body: some View {
        let width = layout.radius * (isBroken ? 0.2 : 0.1)
        let dashes = isBroken ? [layout.radius * 0.5, layout.radius * 0.5] : []
        ScaledToFrame(path: Path(tiles: tiles, in: layout, inset: width * 0.6), size: layout.size)
            .stroke(.black.opacity(0.75), style: StrokeStyle(lineWidth: width, dash: dashes))
            .animation(nil, value: tiles)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The checkmated king's tile, red. It fades in once the king has landed on it, on its side
/// (`BoardTheme.mateTile`), and goes at once: stepped back from the mate, the board is as it was.
struct BoardMateTile: View {
    let tile: Cell?
    let layout: BoardLayout
    let reducesMotion: Bool

    var body: some View {
        ZStack {
            if let tile {
                let path = ScaledToFrame(path: Path(tiles: [tile], in: layout), size: layout.size)
                ZStack {
                    path.fill(BoardTheme.check)
                    // Covers the hairline that smoothing leaves between it and the next tile.
                    path.stroke(BoardTheme.check, lineWidth: 0.5)
                }
                .transition(.opacity)
            }
        }
        .animation(tile == nil ? nil : BoardTheme.mateTile(reducesMotion: reducesMotion), value: tile)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Where the piece picked up may go, on the empty tiles: a dot in the middle of each, as chess.com
/// marks it, or a star on one a pawn would be promoted on (Sawyer, December 2026). A tile whose
/// piece would be taken has nothing: the piece glows red instead (`CaptureGlow`; Sawyer, December
/// 2026). Not a tint, which is the last move's (`BoardTint`), and still.
struct BoardTargets: View {
    let tiles: [Cell]
    /// The tiles that hold a piece.
    let occupied: Set<Cell>
    /// The tiles the piece, a pawn, would be promoted on.
    let promotions: Set<Cell>
    /// How far the board is turned, which the stars are turned back by, to point up.
    let turn: Angle
    let layout: BoardLayout

    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            ScaledToFrame(path: dots, size: layout.size)
                .fill(theme.target)
            ScaledToFrame(path: stars, size: layout.size)
                .fill(theme.target)
        }
        .animation(nil, value: tiles)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dots: Path {
        let radius = layout.radius * 0.3
        var path = Path()
        for tile in tiles where !occupied.contains(tile) && !promotions.contains(tile) {
            let center = layout.center(of: tile)
            path.addEllipse(in: CGRect(
                x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        return path
    }

    /// A five-pointed star on each empty tile a pawn would be promoted on, about as much colour
    /// as a dot.
    private var stars: Path {
        let outer = layout.radius * 0.45
        let inner = outer * 0.48
        // Pointing up on screen: in the board's own frame, up turned back by the board's turn.
        let up = -Double.pi / 2 - turn.radians
        var path = Path()
        for tile in tiles where promotions.contains(tile) && !occupied.contains(tile) {
            let center = layout.center(of: tile)
            path.addLines((0..<10).map { point in
                let radius = point.isMultiple(of: 2) ? outer : inner
                let angle = up + Double(point) * .pi / 5
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            })
            path.closeSubpath()
        }
        // Its points softened, as a symbol's are: one shape, since the colour is see-through and
        // a line drawn over the fill would show.
        let rim = path.strokedPath(StrokeStyle(lineWidth: layout.radius * 0.06, lineJoin: .round))
        return path.union(rim)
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
        let path = ScaledToFrame(
            path: Path(tiles: tiles, in: layout, inset: width * 0.3), size: layout.size)
        return ZStack {
            path.fill(color.opacity(0.3))
            path.stroke(color, lineWidth: width)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A path drawn for a board of `size`, scaled to the frame it is drawn in, which is another size
/// only while the board's frame glides to `size`: so that it grows and shrinks with the tiles
/// (`BoardTiles`).
struct ScaledToFrame: Shape {
    let path: Path
    let size: CGSize

    func path(in rect: CGRect) -> Path {
        guard size.width > 0, size.height > 0 else { return path }
        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / size.width, y: rect.height / size.height))
    }
}
