/// A tile's place on an endless hex grid, in axial coordinates.
///
/// `q` counts files from left to right and `r` counts tiles up a file. The direction from any tile
/// to its upper-right neighbour is always `(1, 0)`, whichever half of the board it is on, so no rule
/// needs left, centre and right cases.
public struct HexCoordinate: Hashable, Sendable {
    public var q: Int
    public var r: Int

    public init(q: Int, r: Int) {
        self.q = q
        self.r = r
    }

    public static func + (tile: HexCoordinate, step: HexVector) -> HexCoordinate {
        HexCoordinate(q: tile.q + step.q, r: tile.r + step.r)
    }
}

/// A step from one tile to another.
public struct HexVector: Hashable, Sendable {
    public var q: Int
    public var r: Int

    public init(q: Int, r: Int) {
        self.q = q
        self.r = r
    }

    public static func + (a: HexVector, b: HexVector) -> HexVector {
        HexVector(q: a.q + b.q, r: a.r + b.r)
    }

    public static func * (step: HexVector, count: Int) -> HexVector {
        HexVector(q: step.q * count, r: step.r * count)
    }

    public static prefix func - (step: HexVector) -> HexVector {
        HexVector(q: -step.q, r: -step.r)
    }
}

// MARK: - Directions

extension HexVector {
    public static let up = HexVector(q: 0, r: 1)
    public static let upRight = HexVector(q: 1, r: 0)
    public static let downRight = HexVector(q: 1, r: -1)
    public static let down = HexVector(q: 0, r: -1)
    public static let downLeft = HexVector(q: -1, r: 0)
    public static let upLeft = HexVector(q: -1, r: 1)

    /// The six directions across a tile's edges, clockwise from up. A rook's.
    public static let orthogonals = [up, upRight, downRight, down, downLeft, upLeft]

    /// The six directions through a tile's corners, clockwise from one o'clock. A bishop's.
    public static let diagonals = orthogonals.indices.map { orthogonals[$0] + orthogonals[($0 + 1) % 6] }

    /// The twelve knight jumps: two tiles straight, then one to either side.
    public static let knightJumps = orthogonals.indices.flatMap { i in
        [orthogonals[i] * 2 + orthogonals[(i + 1) % 6], orthogonals[i] * 2 + orthogonals[(i + 5) % 6]]
    }
}

// MARK: - Seeing the board from the other side

/// How Black's army and Black's "forward" relate to White's.
public enum Mirror: Hashable, Sendable {
    /// Top to bottom: each piece faces its counterpart on the same file. Gliński's.
    case flipped
    /// Turned half way round: each piece faces its counterpart on the opposite file.
    case rotated

    func apply(to step: HexVector) -> HexVector {
        switch self {
        case .flipped: HexVector(q: step.q, r: -step.q - step.r)
        case .rotated: -step
        }
    }

    /// Mirrors a tile about the centre of the grid, where `BoardShape.hexagon` is built.
    func apply(to tile: HexCoordinate) -> HexCoordinate {
        let step = apply(to: HexVector(q: tile.q, r: tile.r))
        return HexCoordinate(q: step.q, r: step.r)
    }
}
