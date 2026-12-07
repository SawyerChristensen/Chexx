// Draws a Hex Chess invite's link preview: the 1200 × 630 picture Messages shows under an invite
// link. It is the same for every game code, and lives in the website's repository:
//
//   swift scripts/invite-card.swift ~/Documents/GitHub/OwlOrchardWebsite/public/assets/hexchess-invite-card.jpg

import AppKit
import SwiftUI

guard CommandLine.arguments.count == 2 else {
    fatalError("usage: swift scripts/invite-card.swift <output.jpg>")
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

// The iMessage menu's board, and the app's icon as Icon Composer draws it.
let boardImage = NSImage(contentsOf: repo.appendingPathComponent(
    "HexChessMessages/Assets.xcassets/StartingPositionsSmall.imageset/StartingPositions.png"))!
let iconFile = FileManager.default.temporaryDirectory.appendingPathComponent("hexchess-invite-icon.png")
let export = try Process.run(
    URL(fileURLWithPath: "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"),
    arguments: [
        repo.appendingPathComponent("HexChess/Resources/HCLiquidGlass.icon").path,
        "--export-image", "--output-file", iconFile.path, "--platform", "iOS", "--rendition", "Default",
        "--width", "1024", "--height", "1024", "--scale", "1",
    ])
export.waitUntilExit()
let iconImage = NSImage(contentsOf: iconFile)!

func colour(_ value: UInt32) -> Color {
    Color(
        red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
        blue: Double(value & 255) / 255)
}

/// The shape of the menu's buttons: a rectangle with pointed ends.
struct PointedEnds: Shape {
    func path(in rect: CGRect) -> Path {
        let point = rect.height / 4
        var path = Path()
        path.addLines([
            CGPoint(x: rect.minX, y: rect.midY), CGPoint(x: rect.minX + point, y: rect.minY),
            CGPoint(x: rect.maxX - point, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY),
            CGPoint(x: rect.maxX - point, y: rect.maxY), CGPoint(x: rect.minX + point, y: rect.maxY),
        ])
        path.closeSubpath()
        return path
    }
}

/// The icon and name upper left, the starting board rising from the lower left, and what to do.
struct InviteCard: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white
            Image(nsImage: boardImage).resizable().interpolation(.high)
                .frame(width: 660, height: 660 * boardImage.size.height / boardImage.size.width)
                .rotationEffect(.degrees(15))
                .shadow(color: .black.opacity(0.16), radius: 34, y: 14)
                .position(x: 255, y: 600)
            name.padding(.leading, 70).padding(.top, 66)
            join.position(x: 880, y: 360)
        }
        .frame(width: 1200, height: 630)
        .clipped()
    }

    private var name: some View {
        HStack(spacing: 29) {
            Image(nsImage: iconImage).resizable().interpolation(.high)
                .frame(width: 132, height: 132)
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
            Text("Hex Chess")
                .font(.system(size: 75, weight: .semibold, design: .serif))
                .foregroundStyle(colour(0x111111))
        }
        .fixedSize()
    }

    /// Drawn like a button; the whole preview is what is tapped.
    private var join: some View {
        VStack(spacing: 26) {
            Text("Join Game")
                .font(.system(size: 66, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
                .frame(width: 470, height: 140)
                // The beige theme's accent.
                .background(colour(0xE8AB6F), in: PointedEnds())
                .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            Text("Your move!")
                .font(.system(size: 56, design: .serif))
                .foregroundStyle(colour(0x8A8A8E))
        }
    }
}

try MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: InviteCard())
    renderer.scale = 1
    let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
    try bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.92])!.write(to: output)
}
print("Wrote \(output.path)")
