import HexChessUI
import SwiftUI

/// The words on one of the menu's hexagon-ended buttons, with a symbol before them if it has one
/// (Back's chevron, Share Code's arrow), or after them (Start's arrow, which points the way on to
/// the board; Sawyer, December 2026).
///
/// One filled button per page is the thing to press; the rest are outlined. Every button is the
/// same height; `large` is the main button's lettering, `regular` that of the ones beside or under
/// it, which is smaller to fit two side by side. All of it is a phone's size, times `menuScale`.
struct MenuButtonLabel: View {
    enum Size {
        case large, regular

        var fontSize: CGFloat { self == .large ? 30 : 24 }

        /// Between a symbol and the words: Share Code's, at the large size, stood too close to
        /// them at Back's gap (Sawyer, December 2026).
        var symbolGap: CGFloat { self == .large ? 12 : 6 }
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
    /// After the words: a forward arrow, which a right-to-left language turns round.
    let trailingImage: String?
    let size: Size
    let style: Style
    /// The button waits on something: a spinner in the words' place, on the button's own shape.
    /// Only on a filled button, whose words' colour it takes.
    let isWaiting: Bool

    @Environment(\.menuScale) private var scale

    init(
        _ title: LocalizedStringKey, systemImage: String? = nil, trailingImage: String? = nil, size: Size = .large,
        style: Style = .filled, isWaiting: Bool = false
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingImage = trailingImage
        self.size = size
        self.style = style
        self.isWaiting = isWaiting
    }

    var body: some View {
        HStack(spacing: size.symbolGap * scale) {
            if let systemImage {
                // The words say it all to VoiceOver, as with the trailing one.
                symbol(systemImage)
                    .accessibilityHidden(true)
            }
            Text(title)
            if let trailingImage {
                // Only where the words lead: VoiceOver reads the button by them.
                symbol(trailingImage)
                    .accessibilityHidden(true)
            }
        }
        .font(.system(size: size.fontSize * scale, weight: .semibold, design: .serif))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .menuButtonFace(style)
        // Out here, so that the face hides only the words, still there to keep the button's size.
        .transformEnvironment(\.menuWordsHidden) { $0 = $0 || isWaiting }
        .overlay {
            if isWaiting { MenuButtonSpinner() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(isWaiting ? Text("Waiting") : Text(verbatim: ""))
        // The menu's type does not grow with the text size: held, a button shows its words large.
        .accessibilityShowsLargeContentViewer {
            if let image = systemImage ?? trailingImage { Image(systemName: image) }
            Text(title)
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size.fontSize * 0.75 * scale, weight: .semibold))
    }
}

/// A filled button while it waits on something: a spinner where its words were, in the colour of
/// a filled button's words.
struct MenuButtonSpinner: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ProgressView()
            .tint(colorScheme == .dark ? MenuBackground.color(colorScheme) : .white)
            // What is waited on is said by the words beside it, or the button's value.
            .accessibilityHidden(true)
    }
}

/// A filled button's face while a page waits on someone: what it is doing, with a spinner unless it
/// has given up, over a line on what to do. Join looking nearby, and SharePlay waiting for the
/// other player.
struct MenuStatusFace: View {
    let title: LocalizedStringKey
    let caption: LocalizedStringKey
    var isBusy = true

    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 2 * scale) {
            HStack(spacing: 8 * scale) {
                if isBusy {
                    MenuButtonSpinner()
                        .controlSize(.small)
                }
                Text(title)
                    .font(.system(size: 24 * scale, weight: .semibold, design: .serif))
            }
            Text(caption)
                .font(.system(size: 13 * scale, weight: .medium))
                .opacity(0.85)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .menuButtonFace(.filled)
        .accessibilityElement(children: .combine)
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

private struct MenuButtonFace: ViewModifier {
    let style: MenuButtonLabel.Style

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.menuScale) private var scale
    @Environment(\.menuWordsHidden) private var wordsHidden
    @Environment(\.menuFacesHandedOver) private var faceHandedOver
    @Environment(\.pointerIsOver) private var pointerIsOver
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.menuIsRaised) private var isRaised

    func body(content: Content) -> some View {
        words(content)
            .foregroundStyle(style == .filled ? filledWords : outlinedWords)
            .overlay {
                #if os(macOS)
                if style == .outlined {
                    // The same words in the filled buttons' colour, shown where the accent has
                    // swept, so each letter turns as the edge crosses it (`MenuButtonHover`).
                    words(content)
                        .foregroundStyle(filledText)
                        .mask { swipe.animation(MenuSwipe.animation, value: isLit) }
                        .accessibilityHidden(true)
                }
                #endif
            }
            .background {
                shape
                    .opacity(faceHandedOver ? 0 : 1)
                    .animation(nil, value: faceHandedOver)
            }
            .contentShape(HexagonEdgeRectangleShape())
            .preference(key: ShowsItsOwnHover.self, value: true)
    }

    /// The label, out of sight while a page turns, padded and framed to the button's size.
    private func words(_ content: Content) -> some View {
        content
            .blur(radius: wordsHidden ? 8 * scale : 0)
            .opacity(wordsHidden ? 0 : 1)
            // Clear of the pointed ends, which take a quarter of the height on each side; the
            // letters sit in the middle, where the ends are narrowest, so no more than that, and
            // Create Game fits beside Join Game at full size.
            .padding(.horizontal, MenuButtonLabel.height * scale / 4)
            .frame(maxWidth: .infinity)
            .frame(height: MenuButtonLabel.height * scale)
    }

    @ViewBuilder
    private var shape: some View {
        switch style {
        case .filled:
            HexagonEdgeRectangleShape().fill(isLit ? theme.lightTile : theme.accent)
        case .outlined:
            HexagonEdgeRectangleShape()
                .fill(MenuBackground.color(colorScheme, raised: isRaised))
                .overlay {
                    swipe
                        .fill(theme.accent)
                        .animation(MenuSwipe.animation, value: isLit)
                        .clipShape(HexagonEdgeRectangleShape())
                }
                .overlay(
                    HexagonEdgeRectangleShape().stroke(theme.accent, lineWidth: 2 * scale)
                        .padding(scale))
        }
    }

    /// How far the accent has swept across an outlined button under the pointer.
    private var swipe: MenuSwipe {
        MenuSwipe(progress: isLit ? 1 : 0)
    }

    /// The pointer is over the button, which can be pressed. Only ever on the Mac.
    private var isLit: Bool {
        pointerIsOver && isEnabled
    }

    /// White, or in dark mode the colour the button stands on, cut out of the accent: white on the
    /// beige read too faintly there (Sawyer, December 2026).
    private var filledText: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme, raised: isRaised) : .white
    }

    /// An outlined button's words: the darkened accent, or in dark mode white inside the accent's
    /// outline, which reads better on black than the accent did (Sawyer, December 2026). The
    /// iMessage app's are the same (`MessagesButtonLabel`).
    private var outlinedWords: Color {
        colorScheme == .dark ? .white : theme.words(in: colorScheme)
    }

    /// A filled button's words: on the lightest tile's colour under the pointer, the darkened
    /// accent, which reads on it in either mode.
    private var filledWords: Color {
        isLit ? theme.words(in: .light) : filledText
    }
}
