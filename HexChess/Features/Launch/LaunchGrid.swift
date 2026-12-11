import CoreGraphics
import SwiftUI

/// The launch screen's board, worked out so that SwiftUI can draw it: 1.x's hex grid in the beige
/// theme's three shades, flat-topped tiles, one in the middle of the window with the white king
/// logo on it. The launch picture (`LaunchGrid` in the asset catalogue, which
/// `scripts/launch-grid.swift` draws) is this board at these sizes, so the app's first frame is
/// the picture iOS was showing: change one only with the other.
struct LaunchGrid: Equatable {
    /// A tile's side, which is also how far its corners are from its centre, in points.
    let side: CGFloat
    /// The middle tile's centre: the window's.
    let middle: CGPoint

    /// iOS picks the launch picture made for the kind of device and shows it at its own size.
    static let phoneSide: CGFloat = 42
    static let padSide: CGFloat = 60
    /// The king logo's picture, a square, is this many sides wide, centred on the middle tile.
    static let kingPerSide: CGFloat = 1.5


    /// A tile, in axial coordinates: `q` counts columns to the right, `r` tiles down a column.
    struct Tile: Hashable {
        let q: Int
        let r: Int

        static let middle = Tile(q: 0, r: 0)
    }

    private static let root3 = 3.squareRoot()

    init(side: CGFloat, in size: CGSize) {
        self.side = side
        middle = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    var kingSide: CGFloat { side * Self.kingPerSide }

    func centre(of tile: Tile) -> CGPoint {
        CGPoint(
            x: middle.x + 1.5 * side * CGFloat(tile.q),
            y: middle.y + Self.root3 * side * (CGFloat(tile.r) + CGFloat(tile.q) / 2))
    }

    /// Which of `AppTheme.tiles` the tile is: 0 for the king's, the middle shade. No two tiles
    /// that touch are alike.
    func shade(of tile: Tile) -> Int {
        ((tile.r - tile.q) % 3 + 3) % 3
    }

    func hexagon(_ tile: Tile) -> Path {
        let centre = centre(of: tile)
        var path = Path()
        for corner in 0..<6 {
            let angle = Double(corner) * .pi / 3
            let point = CGPoint(x: centre.x + side * cos(angle), y: centre.y + side * sin(angle))
            corner == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }

    /// How many tiles' steps apart two tiles are: the ring round `from` that `to` is in.
    func steps(from: Tile, to: Tile) -> Int {
        let dq = to.q - from.q, dr = to.r - from.r
        return (abs(dq) + abs(dr) + abs(dq + dr)) / 2
    }

    /// The tile `point` is on.
    func tile(at point: CGPoint) -> Tile {
        let x = (point.x - middle.x) / side, y = (point.y - middle.y) / side
        let q = 2 * x / 3
        let r = -x / 3 + Self.root3 * y / 3
        // The nearest whole cube coordinates, the one furthest out put right by the other two.
        var (rq, rr, rs) = (q.rounded(), r.rounded(), (-q - r).rounded())
        let (dq, dr, ds) = (abs(rq - q), abs(rr - r), abs(rs - (-q - r)))
        if dq > dr && dq > ds {
            rq = -rr - rs
        } else if dr > ds {
            rr = -rq - rs
        } else {
            rs = -rq - rr
        }
        return Tile(q: Int(rq), r: Int(rr))
    }

    /// Every tile any part of which is in a window of `size`.
    func tiles(in size: CGSize) -> [Tile] {
        let columns = Int((size.width / 2) / (1.5 * side)) + 2
        let rows = Int((size.height / 2) / (Self.root3 * side)) + columns / 2 + 2
        var tiles: [Tile] = []
        for q in -columns...columns {
            for r in -rows...rows {
                let centre = centre(of: Tile(q: q, r: r))
                if centre.x > -side, centre.x < size.width + side,
                   centre.y > -side, centre.y < size.height + side {
                    tiles.append(Tile(q: q, r: r))
                }
            }
        }
        return tiles
    }
}

/// When each part of the launch animation happens, in seconds from when it begins. The king
/// glides from the middle tile to the tile nearest the menu's logo, as a piece moves, then grows
/// into the logo where it stands. As it leaves that tile the tiles fade, that one first and then
/// ring by ring round it, a ring's tiles together, each ring fading quickly enough that only one
/// or two are fading at once (Sawyer, December 2026: tiles fading by their distance alone blurred
/// several rings into one), and the menu shows through. Where no logo is on screen (a game,
/// another tab), the king fades where it stands and the tiles fade from the middle.
struct LaunchChoreography {
    let grid: LaunchGrid
    let size: CGSize
    /// The menu's logo, in the window, if it is on screen: where the king ends.
    let logo: CGRect?
    /// Low Motion or Reduce Motion: the board fades as one, where it stands.
    let isStill: Bool

    static let glide: TimeInterval = 0.5
    static let grow: TimeInterval = 0.6
    /// From the first ring starting to fade to the furthest one starting, unless each ring would
    /// then wait longer than `longestStep` for the one before it.
    static let spread: TimeInterval = 0.55
    static let longestStep: TimeInterval = 0.06
    /// How long a ring takes to fade, in the steps between one ring and the next.
    static let fadeInSteps = 1.6
    /// The king fading where it stands, when there is no logo.
    static let vanish: TimeInterval = 0.25
    /// The whole board's fade, still.
    static let stillFade: TimeInterval = 0.3

    struct King: Equatable {
        /// The logo's picture, a square.
        var frame: CGRect
        var opacity: Double
        /// How far the logo has turned into the page's own: its dark-mode outline, its shadow.
        var onPage: Double
    }

    /// The tile the king glides to: the one nearest the logo, except that where the logo is more
    /// above him than beside him, he goes straight up his own column, to the tile level with it,
    /// and moves the rest of the way as he grows. On a closed iPhone Duo the tab rail down the
    /// right puts the logo a little left of the middle, and the nearest tile was up and to the
    /// left (Sawyer, December 2026: two tiles straight up looked right).
    var stop: LaunchGrid.Tile {
        guard let logo, !isStill else { return .middle }
        let target = CGPoint(x: logo.midX, y: logo.midY)
        let rise = target.y - grid.middle.y
        guard abs(rise) > abs(target.x - grid.middle.x) else { return grid.tile(at: target) }
        let row = grid.centre(of: LaunchGrid.Tile(q: 0, r: 1)).y - grid.middle.y
        return LaunchGrid.Tile(q: 0, r: Int((rise / row).rounded()))
    }

    private var glideTime: TimeInterval { stop == .middle ? 0 : Self.glide }

    /// When the tiles start to fade: as the king leaves its tile.
    private var fadeStart: TimeInterval { glideTime }

    /// The furthest ring round the stop that any part of the window is in.
    var lastRing: Int {
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height),
                       CGPoint(x: size.width, y: size.height)]
        return corners.map { grid.steps(from: stop, to: grid.tile(at: $0)) }.max() ?? 0
    }

    /// The time between one ring starting to fade and the next.
    var step: TimeInterval {
        min(Self.longestStep, Self.spread / Double(max(lastRing, 1)))
    }

    private var ringFade: TimeInterval { step * Self.fadeInSteps }

    var duration: TimeInterval {
        if isStill { return Self.stillFade }
        let king = logo == nil ? Self.vanish : Self.grow
        return fadeStart + max(king, Double(lastRing) * step + ringFade)
    }

    func king(at time: TimeInterval) -> King {
        let side = grid.kingSide
        let start = CGRect(centre: grid.centre(of: .middle), side: side)
        if isStill {
            return King(frame: start, opacity: 1 - progress(time, from: 0, over: Self.stillFade), onPage: 0)
        }
        guard let logo else {
            return King(frame: start, opacity: 1 - progress(time, from: 0, over: Self.vanish), onPage: 0)
        }
        let stopCentre = grid.centre(of: stop)
        if time < glideTime {
            let along = eased(progress(time, from: 0, over: Self.glide))
            return King(
                frame: CGRect(centre: mix(start.centre, stopCentre, along), side: side), opacity: 1, onPage: 0)
        }
        let along = eased(progress(time, from: glideTime, over: Self.grow))
        let frame = CGRect(
            centre: mix(stopCentre, logo.centre, along), side: side + (logo.height - side) * along)
        return King(frame: frame, opacity: 1, onPage: along)
    }

    /// How much of `tile` is left, from 1 to 0.
    func opacity(of tile: LaunchGrid.Tile, at time: TimeInterval) -> Double {
        opacity(inRing: grid.steps(from: stop, to: tile), at: time, step: step)
    }

    /// The same, for a tile `ring` steps from the stop, with the time between rings worked out once
    /// for the whole board.
    func opacity(inRing ring: Int, at time: TimeInterval, step: TimeInterval) -> Double {
        if isStill { return 1 - progress(time, from: 0, over: Self.stillFade) }
        let starts = fadeStart + Double(ring) * step
        return 1 - progress(time, from: starts, over: step * Self.fadeInSteps)
    }

    private func progress(_ time: TimeInterval, from start: TimeInterval, over length: TimeInterval) -> Double {
        min(max((time - start) / length, 0), 1)
    }

    private func eased(_ progress: Double) -> Double {
        UnitCurve.easeInOut.value(at: progress)
    }

    private func mix(_ from: CGPoint, _ to: CGPoint, _ along: Double) -> CGPoint {
        CGPoint(x: from.x + (to.x - from.x) * along, y: from.y + (to.y - from.y) * along)
    }
}

extension CGRect {
    init(centre: CGPoint, side: CGFloat) {
        self.init(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side)
    }

    var centre: CGPoint { CGPoint(x: midX, y: midY) }
}

