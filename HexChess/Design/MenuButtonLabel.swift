import SwiftUI

/// The words on one of the menu's hexagon-ended buttons, with a symbol before them if it has one
/// (Back's chevron).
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
    let systemImage: String?
    let size: Size
    let style: Style

    @Environment(\.menuScale) private var scale

    init(
        _ title: LocalizedStringKey, systemImage: String? = nil, size: Size = .large, style: Style = .filled
    ) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.style = style
    }

    var body: some View {
        HStack(spacing: 6 * scale) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: size.fontSize * 0.75 * scale, weight: .semibold))
            }
            Text(title)
        }
        .font(.system(size: size.fontSize * scale, weight: .semibold, design: .serif))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .menuButtonFace(style)
    }

    /// The accent darkened in light mode: the accent itself on white is too faint to read.
    static func outlinedText(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .accentColor : Color(red: 0.64, green: 0.40, blue: 0.18)
    }
}

extension View {
    /// The shape, height and colours of a menu button, around any label: `MenuButtonLabel`'s words,
    /// or a game's code. On the Play tab the label can go out of sight while the shape stays
    /// (`menuWordsHidden`), and the shape be handed to another's (`menuFacesHandedOver`), so that a
    /// button changes its words and keeps its shape (`MenuMorph`).
    func menuButtonFace(_ style: MenuButtonLabel.Style) -> some View {
        modifier(MenuButtonFace(style: style))
    }
}

/// How the Play tab's buttons answer a press: pressed in a little. The system's own fades the
/// button nearly away, which left a filled button white for a moment before its page turned.
struct MenuButtonPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

private struct MenuButtonFace: ViewModifier {
    let style: MenuButtonLabel.Style

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.menuScale) private var scale
    @Environment(\.menuWordsHidden) private var wordsHidden
    @Environment(\.menuFacesHandedOver) private var faceHandedOver

    func body(content: Content) -> some View {
        content
            .blur(radius: wordsHidden ? 8 * scale : 0)
            .opacity(wordsHidden ? 0 : 1)
            // Clear of the pointed ends, which take a quarter of the height on each side; the
            // letters sit in the middle, where the ends are narrowest, so no more than that, and
            // Create Game fits beside Join Game at full size.
            .padding(.horizontal, MenuButtonLabel.height * scale / 4)
            .frame(maxWidth: .infinity)
            .frame(height: MenuButtonLabel.height * scale)
            .foregroundStyle(style == .filled ? filledText : MenuButtonLabel.outlinedText(colorScheme))
            .background {
                shape
                    .opacity(faceHandedOver ? 0 : 1)
                    .animation(nil, value: faceHandedOver)
            }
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
}
