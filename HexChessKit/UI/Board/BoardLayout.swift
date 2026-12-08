import CoreGraphics
import HexChessCore

/// Where each tile of a board is drawn. Tiles are flat on top, and White is at the bottom.
struct BoardLayout: Equatable {
    /// From the centre of a tile to any of its corners.
    let radius: CGFloat
    /// The board's own size, which fits inside the size asked for. It keeps a tile's radius clear at
    /// the left and the right, so the board never runs to the edge of the screen.
    let size: CGSize
    private let centers: [CGPoint]

    init(_ board: BoardShape, fitting space: CGSize) {
        let unit = UnitBoard(board)
        radius = max(0, min(space.width / unit.size.width, space.height / unit.size.height))
        size = CGSize(width: unit.size.width * radius, height: unit.size.height * radius)
        centers = unit.centers.map { [radius] in CGPoint(x: $0.x * radius, y: $0.y * radius) }
    }

    /// The size of the largest board that fits in `space` with a tile's radius clear above and
    /// below it, as well as the radius it keeps clear at its sides: drawn at that size, no tile is
    /// nearer than a radius to any edge of `space`.
    static func size(of board: BoardShape, clearOfEdgesIn space: CGSize) -> CGSize {
        let unit = UnitBoard(board).size
        let radius = max(0, min(space.width / unit.width, space.height / (unit.height + 2)))
        return CGSize(width: unit.width * radius, height: unit.height * radius)
    }

    /// Width over height.
    static func aspectRatio(of board: BoardShape) -> CGFloat {
        let size = UnitBoard(board).size
        return size.width / size.height
    }

    func center(of cell: Cell) -> CGPoint { centers[cell.index] }

    /// Where a tile appears with the board turned for a side to be at the bottom.
    func center(of cell: Cell, seenFrom side: Side) -> CGPoint {
        let center = center(of: cell)
        return side == .white ? center : CGPoint(x: size.width - center.x, y: size.height - center.y)
    }

    /// The tile at a point. Just outside the board's edge counts, since fingers are not exact.
    func cell(at point: CGPoint) -> Cell? {
        // The nearest centre is the tile itself, because hexagons are what is nearest to each centre.
        let nearest = centers.indices.min { distance(from: point, to: $0) < distance(from: point, to: $1) }
        guard let nearest, distance(from: point, to: nearest) <= radius else { return nil }
        return Cell(index: nearest)
    }

    private func distance(from point: CGPoint, to index: Int) -> CGFloat {
        hypot(centers[index].x - point.x, centers[index].y - point.y)
    }

    /// How far the board reaches from its middle toward `direction`, a unit vector: to the
    /// farthest corner of a tile that way.
    func reach(toward direction: CGVector) -> CGFloat {
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        return centers.flatMap { Self.corners(center: $0, radius: radius) }
            .map { ($0.x - middle.x) * direction.dx + ($0.y - middle.y) * direction.dy }
            .max() ?? 0
    }

    func hexagon(at cell: Cell) -> [CGPoint] {
        Self.corners(center: center(of: cell), radius: radius)
    }

    static func corners(center: CGPoint, radius: CGFloat) -> [CGPoint] {
        (0..<6).map { corner in
            let angle = CGFloat(corner) * .pi / 3
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
    }
}

/// A board whose tiles have a radius of one, with its top left corner at zero, and one radius
/// clear at each side.
private struct UnitBoard {
    let centers: [CGPoint]
    let size: CGSize

    init(_ board: BoardShape) {
        let halfHeight = CGFloat(3).squareRoot() / 2
        let points = board.coordinates.map { tile in
            CGPoint(x: CGFloat(tile.q) * 1.5, y: -CGFloat(2 * tile.r + tile.q) * halfHeight)
        }
        // The outermost tiles' side corners are one radius out from their centres.
        let corner: CGFloat = 1
        let margin: CGFloat = 1
        let left = points.map(\.x).min()! - corner - margin
        let right = points.map(\.x).max()! + corner + margin
        let top = points.map(\.y).min()! - halfHeight
        let bottom = points.map(\.y).max()! + halfHeight
        centers = points.map { CGPoint(x: $0.x - left, y: $0.y - top) }
        size = CGSize(width: right - left, height: bottom - top)
    }
}
