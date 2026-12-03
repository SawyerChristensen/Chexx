import SwiftUI

/// The words on one of the menu's hexagon-ended buttons.
///
/// One filled button per page is the thing to press; the rest are outlined. `large` is that main
/// button, `regular` the ones beside or under it.
struct MenuButtonLabel: View {
    enum Size {
        case large, regular

        var height: CGFloat { self == .large ? 60 : 50 }
        var fontSize: CGFloat { self == .large ? 24 : 20 }
    }

    enum Style {
        case filled, outlined
    }

    /// How wide the menu's buttons and pickers are, so that they line up: wide enough for the level
    /// picker's four names.
    static let width: CGFloat = 320

    let title: LocalizedStringKey
    let size: Size
    let style: Style
    /// `nil` fills the width offered, for two buttons side by side.
    let width: CGFloat?

    @Environment(\.colorScheme) private var colorScheme

    init(
        _ title: LocalizedStringKey, size: Size = .large, style: Style = .filled,
        width: CGFloat? = MenuButtonLabel.width
    ) {
        self.title = title
        self.size = size
        self.style = style
        self.width = width
    }

    var body: some View {
        Text(title)
            .font(.system(size: size.fontSize, weight: .semibold, design: .serif))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Clear of the pointed ends, which take a quarter of the height on each side.
            .padding(.horizontal, size.height / 4 + 6)
            .frame(width: width, height: size.height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .foregroundStyle(style == .filled ? filledText : outlinedText)
            .background { shape }
            .contentShape(HexagonEdgeRectangleShape())
    }

    @ViewBuilder
    private var shape: some View {
        switch style {
        case .filled:
            HexagonEdgeRectangleShape().fill(Color.accentColor)
        case .outlined:
            HexagonEdgeRectangleShape()
                .fill(MenuBackground.color(colorScheme))
                .overlay(HexagonEdgeRectangleShape().stroke(Color.accentColor, lineWidth: 2).padding(1))
        }
    }

    private var filledText: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }

    /// The accent darkened in light mode: the accent itself on white is too faint to read.
    private var outlinedText: Color {
        colorScheme == .dark ? .accentColor : Color(red: 0.64, green: 0.40, blue: 0.18)
    }
}

/// The smaller button that closes a full-screen page opened from the menu.
struct CloseButtonLabel: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("Close")
            .font(.system(size: 24, weight: .semibold, design: .serif))
            .padding()
            .frame(minWidth: 189, maxHeight: 47)
            .background(Color.accentColor)
            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
            .clipShape(HexagonEdgeRectangleShape())
    }
}
