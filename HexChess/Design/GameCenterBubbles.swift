import HexChessUI
import SwiftUI

/// Game Center's four bubbles: the shapes of Apple's Game Center glyph (Apple Design Resources,
/// "Games and Game Center", `Game Center - Black.svg`, under Apple's artwork licence, which Sawyer
/// agreed to), each its own shape, in the colours of Game Center's icon. The Profile tab's way into
/// Game Center, at its top left (`ProfileCornerButton`, `TopCorner`).
///
/// Shown, the bubbles come in from the back, the purple first and the blue in front last, each
/// growing out of a blur as an SF Symbol does; hidden, they go the other way, the blue first. They
/// come in the first time they are drawn shown.
struct GameCenterBubbles: View {
    /// Their name at the top left, where the other tabs' icons are SF Symbols' names (`TopCorner`).
    static let symbol = "gamecenter.bubbles"

    /// The point size of the SF Symbols beside them, whose large scale they match.
    let pointSize: CGFloat
    var isShown = true

    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    @State private var hasAppeared = false

    /// The glyph's height for SF Symbols of `pointSize` at the large scale, as tall as they are:
    /// measured against the settings gear beside it.
    static func side(for pointSize: CGFloat) -> CGFloat {
        pointSize * 1.31
    }

    var body: some View {
        let side = Self.side(for: pointSize)
        ZStack {
            ForEach(Bubble.allCases) { bubble in
                BubbleShape(bubble: bubble)
                    .fill(bubble.gradient)
                    .scaleEffect(isVisible || lowMotionEnabled ? 1 : 0.3, anchor: bubble.middle)
                    .blur(radius: isVisible || lowMotionEnabled ? 0 : side * 0.1)
                    .opacity(isVisible ? 1 : 0)
                    .animation(animation(for: bubble), value: isVisible)
            }
        }
        .frame(width: side, height: side)
        .onAppear { hasAppeared = true }
        .accessibilityHidden(true)
    }

    private var isVisible: Bool {
        isShown && hasAppeared
    }

    /// In from the back and out from the front, each bubble a beat after the last.
    private func animation(for bubble: Bubble) -> Animation {
        if lowMotionEnabled { return .easeInOut(duration: 0.16) }
        let beat = 0.05
        if isVisible {
            return .spring(duration: 0.32, bounce: 0.35).delay(Double(bubble.rawValue) * beat)
        }
        return .easeIn(duration: 0.13).delay(Double(Bubble.allCases.count - 1 - bubble.rawValue) * beat)
    }
}

/// The bubbles from the back to the front, the order they come in.
private nonisolated enum Bubble: Int, CaseIterable, Identifiable {
    case purple, yellow, big, blue

    var id: Self { self }

    /// Its outline, as Apple's glyph has it: the point it starts from, then each curve's two
    /// controls and its end, as fractions of the glyph's box, which is as wide as it is tall.
    var outline: [CGFloat] {
        switch self {
        case .purple:
            [0.3782, 1, 0.4279, 1, 0.4731, 0.9804, 0.5065, 0.9486, 0.4785, 0.9252, 0.4551, 0.8972, 0.4363,
             0.8655, 0.4246, 0.8663, 0.4129, 0.8672, 0.4008, 0.8672, 0.3248, 0.8672, 0.2533, 0.8484, 0.1903,
             0.8145, 0.1903, 0.8195, 0.1907, 0.8237, 0.1911, 0.8287, 0.1995, 0.9244, 0.2801, 1, 0.3782, 1]
        case .yellow:
            [0.9706, 0.302, 0.9706, 0.1358, 0.8352, 0, 0.669, 0, 0.6422, 0, 0.6168, 0.0038, 0.5921, 0.0109,
             0.7379, 0.0794, 0.8411, 0.2247, 0.8494, 0.3947, 0.8799, 0.4081, 0.9079, 0.4256, 0.933, 0.447,
             0.9572, 0.4039, 0.9706, 0.3546, 0.9706, 0.302]
        case .big:
            [0.0178, 0.4177, 0.0178, 0.627, 0.1857, 0.797, 0.3949, 0.8003, 0.3987, 0.8003, 0.4025, 0.8003,
             0.4062, 0.7999, 0.3962, 0.7678, 0.3904, 0.7335, 0.3904, 0.6976, 0.3904, 0.5155, 0.5378, 0.3684,
             0.7195, 0.3684, 0.7404, 0.3684, 0.7604, 0.3705, 0.7805, 0.3743, 0.7592, 0.1834, 0.5975, 0.0347,
             0.4008, 0.0347, 0.189, 0.0347, 0.0178, 0.2059, 0.0178, 0.4177]
        case .blue:
            [0.7195, 0.9603, 0.8649, 0.9603, 0.9822, 0.8429, 0.9822, 0.6976, 0.9822, 0.5522, 0.8649, 0.4348,
             0.7195, 0.4348, 0.5746, 0.4348, 0.4568, 0.5522, 0.4568, 0.6976, 0.4568, 0.8429, 0.5746, 0.9603,
             0.7195, 0.9603]
        }
    }

    /// Its own box, as fractions of the glyph's.
    private var box: (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        switch self {
        case .purple: (0.1903, 0.5065, 0.8145, 1)
        case .yellow: (0.5921, 0.9706, 0, 0.447)
        case .big: (0.0178, 0.7805, 0.0347, 0.8003)
        case .blue: (0.4568, 0.9822, 0.4348, 0.9603)
        }
    }

    /// The middle of its box, which it grows from.
    var middle: UnitPoint {
        within(.center)
    }

    /// Its colours, taken from Game Center's icon, across the bubble.
    var gradient: LinearGradient {
        switch self {
        case .purple:
            LinearGradient(colors: [Color(rgb: 0x913CFA), Color(rgb: 0xBB43D0)],
                           startPoint: within(.leading), endPoint: within(.trailing))
        case .yellow:
            LinearGradient(colors: [Color(rgb: 0xFFD913), Color(rgb: 0xFFBB2D)],
                           startPoint: within(.top), endPoint: within(.bottom))
        case .big:
            LinearGradient(colors: [Color(rgb: 0xFF881C), Color(rgb: 0xFA3859), Color(rgb: 0xFF1EA0)],
                           startPoint: within(.topTrailing), endPoint: within(.bottomLeading))
        case .blue:
            LinearGradient(colors: [Color(rgb: 0x4862E6), Color(rgb: 0x42AAF0), Color(rgb: 0x44DBF7)],
                           startPoint: within(.bottomLeading), endPoint: within(.topTrailing))
        }
    }

    /// A point of its own box, in the glyph's: a gradient on a shape spans the shape's whole frame.
    private func within(_ point: UnitPoint) -> UnitPoint {
        UnitPoint(x: box.minX + (box.maxX - box.minX) * point.x, y: box.minY + (box.maxY - box.minY) * point.y)
    }
}

private nonisolated struct BubbleShape: Shape {
    let bubble: Bubble

    func path(in rect: CGRect) -> Path {
        let outline = bubble.outline
        func point(_ index: Int) -> CGPoint {
            CGPoint(x: rect.minX + outline[index] * rect.width, y: rect.minY + outline[index + 1] * rect.height)
        }
        var path = Path()
        path.move(to: point(0))
        for index in stride(from: 2, to: outline.count, by: 6) {
            path.addCurve(to: point(index + 4), control1: point(index), control2: point(index + 2))
        }
        path.closeSubpath()
        return path
    }
}

private nonisolated extension Color {
    init(rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255)
    }
}
