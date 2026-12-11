// Draws the launch screen: 1.x's hex grid in the beige theme's three shades, the white king
// logo on the tile in the middle. iOS shows the picture centred at its own size and never scales
// it (`UILaunchScreen` in HexChess/Resources/Info.plist), so each picture covers the largest
// screen of its kind, and the tiles are about the size 1.x's launch screen drew them. The app
// draws the same board over its window as it opens, and plays it out into the menu
// (`LaunchGrid` and `LaunchCurtain` in HexChess/Features/Launch): the sides, the shades and the
// king's size here are its, and change only with it.
//
// Writes the LaunchGrid image set:
//
//   swift scripts/launch-grid.swift

import AppKit

let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let assets = repo.appendingPathComponent("HexChess/Resources/Assets.xcassets")
let output = assets.appendingPathComponent("LaunchGrid.imageset")

/// One picture: the screens it covers, in points, and the side of a tile.
struct Grid {
    let idiom: String
    let scale: Int
    let width: Double
    let height: Double
    let side: Double

    var filename: String { "LaunchGrid-\(idiom)@\(scale)x.png" }
}

// 1.x stretched its picture to the screen's height, so a tile's side was 4.8% of it: 41 points
// on a 6.1-inch iPhone, 66 on a 13-inch iPad upright. An iPhone's picture covers the largest
// iPhone upright (440 × 956 points) and the iPhone Duo's inner screen (951 × 669) either way up;
// an iPad's covers a 13-inch iPad (1376 × 1032) either way up. No larger: the picture is held
// whole in memory.
let grids = [
    Grid(idiom: "iphone", scale: 2, width: 960, height: 980, side: 42),
    Grid(idiom: "iphone", scale: 3, width: 960, height: 980, side: 42),
    Grid(idiom: "ipad", scale: 2, width: 1400, height: 1400, side: 60),
]

/// `AppTheme.beige`'s shades: the king's tile, the darkest, the lightest.
let shades: [UInt32] = [0xE8AB6F, 0xD18B47, 0xFFCE9E]

/// The king logo's picture, a square, is this many sides wide, centred on the middle tile
/// (`LaunchGrid.kingPerSide`): its drawing is then as wide as 1.x's king was.
let kingPerSide = 1.5

let king = NSImage(contentsOf: assets.appendingPathComponent(
    "white_king_logo.imageset/white_king_logo_ipad.png"))!
let kingImage = king.cgImage(forProposedRect: nil, context: nil, hints: nil)!

func colour(_ value: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
        blue: CGFloat(value & 255) / 255, alpha: 1)
}

func draw(_ grid: Grid) throws {
    let scale = Double(grid.scale)
    let width = Int(grid.width * scale), height = Int(grid.height * scale)
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    // Points, from the top left corner.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)

    // Flat-topped tiles in axial coordinates, (0, 0) in the middle. Three shades, so that no two
    // tiles that touch are alike: the shade is (r - q) mod 3, the king's tile the first.
    let side = grid.side
    let middle = CGPoint(x: grid.width / 2, y: grid.height / 2)
    let columns = Int(grid.width / (1.5 * side)) / 2 + 2
    let rows = Int(grid.height / (3.squareRoot() * side)) / 2 + columns / 2 + 2
    for q in -columns...columns {
        for r in -rows...rows {
            let centre = CGPoint(
                x: middle.x + 1.5 * side * Double(q),
                y: middle.y + 3.squareRoot() * side * (Double(r) + Double(q) / 2))
            guard centre.x > -side, centre.x < grid.width + side,
                centre.y > -side, centre.y < grid.height + side
            else { continue }
            let hexagon = CGMutablePath()
            for corner in 0..<6 {
                let angle = Double(corner) * .pi / 3
                let point = CGPoint(x: centre.x + side * cos(angle), y: centre.y + side * sin(angle))
                corner == 0 ? hexagon.move(to: point) : hexagon.addLine(to: point)
            }
            hexagon.closeSubpath()
            let shade = colour(shades[((r - q) % 3 + 3) % 3])
            context.setFillColor(shade)
            context.setStrokeColor(shade)
            // A hair of stroke in the tile's own shade, so no seam of another colour shows where
            // two tiles' smoothed edges meet.
            context.setLineWidth(1 / scale)
            context.addPath(hexagon)
            context.drawPath(using: .fillStroke)
        }
    }

    // The king, its picture centred on the middle tile.
    let kingSide = kingPerSide * side
    let kingRect = CGRect(
        x: middle.x - kingSide / 2, y: middle.y - kingSide / 2, width: kingSide, height: kingSide)
    context.saveGState()
    // CGContext draws an image upright in a flipped context only when flipped back round it.
    context.translateBy(x: kingRect.minX, y: kingRect.maxY)
    context.scaleBy(x: 1, y: -1)
    context.interpolationQuality = .high
    context.draw(kingImage, in: CGRect(origin: .zero, size: kingRect.size))
    context.restoreGState()

    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try image.representation(using: .png, properties: [:])!
        .write(to: output.appendingPathComponent(grid.filename))
}

let manager = FileManager.default
try? manager.removeItem(at: output)
try manager.createDirectory(at: output, withIntermediateDirectories: true)
for grid in grids { try draw(grid) }

let images = grids.map { grid in
    ["filename": grid.filename, "idiom": grid.idiom, "scale": "\(grid.scale)x"]
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appendingPathComponent("Contents.json"))
print("Wrote \(grids.count) pictures to \(output.path)")
