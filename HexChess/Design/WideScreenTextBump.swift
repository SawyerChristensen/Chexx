import SwiftUI

// Text styles are point-size fixed, so they look small on iPad and Mac. On wide layouts (a regular
// horizontal size class; always on macOS, which has none) step Dynamic Type up one size, still
// honouring the user's own setting and stopping at .xxxLarge.
private struct WideScreenTextBump: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var isWide: Bool { horizontalSizeClass == .regular }
    #else
    private var isWide: Bool { true }
    #endif

    func body(content: Content) -> some View {
        content.dynamicTypeSize(bumpedSize)
    }

    private var bumpedSize: DynamicTypeSize {
        let sizes = DynamicTypeSize.allCases
        guard isWide,
              let index = sizes.firstIndex(of: dynamicTypeSize),
              index < sizes.firstIndex(of: .xxxLarge)! else { return dynamicTypeSize }
        return sizes[index + 1]
    }
}

extension View {
    func wideScreenTextBump() -> some View {
        modifier(WideScreenTextBump())
    }
}
