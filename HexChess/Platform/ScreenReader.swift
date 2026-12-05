import SwiftUI

extension View {
    /// Keeps `screen` up to date with the whole screen up and down, bars and all, in global
    /// coordinates: this view's frame grown by its safe area insets, which are the bars above and
    /// below it (the status bar and a navigation bar, or the Mac window's title bar and toolbar
    /// with the tabs; the tab bar). For a page that fills the space the bars leave, to place
    /// something at the screen's optical middle rather than the space's (`MenuLayout`).
    ///
    /// Not the frame of a background that ignores the safe area: on iOS 27 and macOS 27 one stays
    /// the size of the view it is behind, and for months the Play tab's menu sat in the middle of
    /// the space under the top bar, lower than it was meant to, with nothing to say so.
    func readsScreen(_ screen: Binding<CGRect>) -> some View {
        onGeometryChange(for: CGRect.self) { proxy in
            let frame = proxy.frame(in: .global)
            let insets = proxy.safeAreaInsets
            return CGRect(
                x: frame.minX, y: frame.minY - insets.top,
                width: frame.width, height: frame.height + insets.top + insets.bottom)
        } action: { screen.wrappedValue = $0 }
    }
}
