import SwiftUI

extension Font {
    /// A text style at the size a phone gives it, on every platform: on an iPhone and an iPad the
    /// style itself, which follows Dynamic Type; on the Mac the style's size on a phone at the
    /// usual text size.
    ///
    /// The Mac's own text styles are about a quarter smaller than a phone's (its headline is 13
    /// points to a phone's 17) and do not follow Dynamic Type. A page made for a phone, with words
    /// in text styles among shapes of fixed sizes (a player's bar, the note in its pill, the
    /// profile's picture over the name), comes out cramped there, its words too small for what is
    /// round them (Sawyer, December 2026). Such a page uses these instead; one meant to look like
    /// any other Mac app's keeps the Mac's.
    public static func phone(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font {
        #if os(macOS)
        .system(size: style.phoneSize, weight: weight ?? style.phoneWeight, design: design)
        #else
        .system(style, design: design, weight: weight)
        #endif
    }
}

#if os(macOS)
private extension Font.TextStyle {
    /// The style's size on an iPhone at the usual text size (Large).
    var phoneSize: CGFloat {
        switch self {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// The headline is the one style with a weight of its own.
    var phoneWeight: Font.Weight? {
        self == .headline ? .semibold : nil
    }
}
#endif
