import SwiftUI

extension View {
    /// A page that scrolls under the tabs' bare top bar (`HomeTopBar`): what scrolls up under the
    /// bar blurs and fades into it, as in Apple's own apps since iOS 26, rather than going under a
    /// frosted band cut off level with the bottom of the bar's icons, with a line along it. iOS 27
    /// draws that band (the hard scroll edge effect) here unless asked for the soft one.
    func softTopEdge() -> some View {
        modifier(SoftTopEdge())
    }
}

private struct SoftTopEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}
