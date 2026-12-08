import SwiftUI

/// A white outline round a piece on the dark background, as the king logo's dark variant has one
/// (Sawyer, December 2026): round both sides' kings and every piece taken, white and black alike.
/// A line, not a glow: the piece's silhouette is drawn white a little to every side and put behind
/// it, which stays sharp where a blurred shadow reads as a smudge. Nothing in light mode.
public struct PieceOutline: ViewModifier {
    /// How far the line stands out from the piece, in points.
    let width: CGFloat

    public init(width: CGFloat) {
        self.width = width
    }

    @Environment(\.colorScheme) private var colorScheme

    /// The silhouette is put at this many points round the piece; a line this thin has no gaps.
    private static let steps = 8

    public func body(content: Content) -> some View {
        if colorScheme == .dark {
            content.background { outline(of: content) }
                // One picture. Where a shadow falls from everything on a card, as on the
                // game-over card, the piece and the eight silhouettes behind it each cast one,
                // nine in all, and the king stood in a black blot.
                .compositingGroup()
        } else {
            content
        }
    }

    private func outline(of content: Content) -> some View {
        ZStack {
            ForEach(0..<Self.steps, id: \.self) { step in
                let angle = Double(step) / Double(Self.steps) * 2 * .pi
                content
                    .brightness(1)
                    .offset(x: width * cos(angle), y: width * sin(angle))
            }
        }
        .accessibilityHidden(true)
    }
}
