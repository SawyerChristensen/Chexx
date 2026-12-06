import SwiftUI

/// How a menu button answers the Mac's pointer (`MenuButtonFace`): an outlined one fills with the
/// accent, swept in from the left along an edge at 60°, its words turning the filled buttons'
/// colour as the edge passes them, and swept back out when the pointer leaves; a filled one turns
/// the board's light beige at once. `crossPlatformHoverEffect()` tells the face the pointer is
/// over it, and leaves the darkening it gives other buttons out.

extension EnvironmentValues {
    /// The pointer is over the button this is in. Only the Mac sets it (`crossPlatformHoverEffect()`).
    @Entry var pointerIsOver = false
}

/// Set by a menu button's face, which answers the pointer itself, so that the button around it
/// does not darken as well.
nonisolated struct ShowsItsOwnHover: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// Everything left of an edge leaning 60° from the horizontal, top foremost, which crosses the
/// rectangle from left to right as `progress` goes from 0 to 1.
nonisolated struct MenuSwipe: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /// The pace of the sweep, in and back out.
    static let animation = Animation.easeOut(duration: 0.3)

    func path(in rect: CGRect) -> Path {
        // How far the top of the edge is ahead of its foot: the height over tan 60°.
        let lean = rect.height / 3.squareRoot()
        let foot = rect.minX - lean + progress * (rect.width + lean)
        let left = rect.minX - lean

        var path = Path()
        path.move(to: CGPoint(x: left, y: rect.minY))
        path.addLine(to: CGPoint(x: foot + lean, y: rect.minY))
        path.addLine(to: CGPoint(x: foot, y: rect.maxY))
        path.addLine(to: CGPoint(x: left, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
