import HexChessCore
import SwiftUI

/// A hexagon, flat on top, as large as fits.
struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width / 2, rect.height / CGFloat(3).squareRoot())
        return Path(hexagon: CGPoint(x: rect.midX, y: rect.midY), radius: radius)
    }
}

extension Path {
    init(hexagon center: CGPoint, radius: CGFloat) {
        self.init()
        addLines(BoardLayout.corners(center: center, radius: radius))
        closeSubpath()
    }

    /// Several tiles at once, each `inset` smaller than its place.
    init(tiles: [Cell], in layout: BoardLayout, inset: CGFloat = 0) {
        self.init()
        for tile in tiles {
            addPath(Path(hexagon: layout.center(of: tile), radius: max(0, layout.radius - inset)))
        }
    }
}
