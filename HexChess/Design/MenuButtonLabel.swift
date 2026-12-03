import SwiftUI

/// The words on one of the menu's hexagon-ended buttons.
///
/// One filled button per page is the thing to press; the rest are outlined. Every button is the
/// same height; `large` is the main button's lettering, `regular` that of the ones beside or under
/// it, which is smaller to fit two side by side. All of it is a phone's size, times `menuScale`.
struct MenuButtonLabel: View {
    enum Size {
        case large, regular

        var fontSize: CGFloat { self == .large ? 30 : 24 }
    }

    static let height: CGFloat = 66

    enum Style {
        case filled, outlined
    }

    /// The widest the menu's buttons and pickers get (`PlayTab` holds them to it). A label fills
    /// the width it is offered, so the buttons and pickers line up, and on a phone they span the
    /// screen less a margin: wide enough for Pass & Play beside Online at full size.
    static let width: CGFloat = 380

    let title: LocalizedStringKey
    let size: Size
    let style: Style

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.menuScale) private var scale

    init(_ title: LocalizedStringKey, size: Size = .large, style: Style = .filled) {
        self.title = title
        self.size = size
        self.style = style
    }

    var body: some View {
        Text(title)
            .font(.system(size: size.fontSize * scale, weight: .semibold, design: .serif))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Clear of the pointed ends, which take a quarter of the height on each side; the
            // letters sit in the middle, where the ends are narrowest, so no more than that, and
            // Create Game fits beside Join Game at full size.
            .padding(.horizontal, Self.height * scale / 4)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height * scale)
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
                .overlay(
                    HexagonEdgeRectangleShape().stroke(Color.accentColor, lineWidth: 2 * scale)
                        .padding(scale))
        }
    }

    private var filledText: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }

    private var outlinedText: Color { Self.outlinedText(colorScheme) }

    /// The accent darkened in light mode: the accent itself on white is too faint to read.
    static func outlinedText(_ colorScheme: ColorScheme) -> Color {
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
