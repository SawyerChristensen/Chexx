import HexChessUI
import SwiftUI

/// A choice of one among a few, in the menu's own look: the options in the menu's serif on a pale
/// hexagon-ended track, the chosen one framed like an outlined menu button, sliding to the next
/// choice. Used in place of a segmented `Picker`, whose system type stays small beside the
/// menu's buttons and does not grow with `menuScale`.
///
/// The frame is one view, which the layout (`Segments`) puts under the chosen option: a new choice
/// only moves it. It is never taken away and put back, as a frame per option was, which left it
/// faded or gone half way through the slide; and the options keep their widths, so nothing else
/// moves with it.
///
/// An option may have a look of its own when chosen (`look`), as the side's does: the frame
/// takes it as it slides, changing colour on the way. Such a picker, in black and white, sits on
/// a grey track (`greyTrack`), where the theme's tint clashed with it (Sawyer, December 2026).
///
/// The control is one accessibility element holding a button per option, the chosen one marked
/// selected; the identifier goes on the whole control (UI tests find an option by its position).
struct MenuPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    /// The chosen option's look, where it is not the menu's own (nil).
    var look: (Value) -> MenuPickerLook? = { _ in nil }
    /// A neutral grey track in place of the pale accent, for a picker in black and white.
    var greyTrack = false
    let title: (Value) -> Text

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @ReducesMotion private var reducesMotion: Bool

    /// The track's height on a phone.
    static var height: CGFloat { 44 }

    var body: some View {
        let chosen = options.firstIndex(of: selection)
        Segments(chosen: chosen ?? 0) {
            chosenFrame
                .opacity(chosen == nil ? 0 : 1)
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        // The picker's own, so the frame slides however the choice changes. The single-player
        // menu's go through `@AppStorage`, and with only `withAnimation` round the press the frame
        // jumped to the new option in one frame.
        .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: selection)
        // And so a look that follows another choice (the CPU's level, the person's side) turns
        // with that choice's frame, not at once.
        .animation(reducesMotion ? nil : .snappy(duration: 0.25), value: look(selection))
        .padding(3 * scale)
        .frame(height: Self.height * scale)
        .background {
            HexagonEdgeRectangleShape().fill(trackColor)
        }
        .accessibilityElement(children: .contain)
    }

    /// The pale accent, or a plain grey, a step off the page in light and dark mode alike.
    private var trackColor: Color {
        greyTrack
            ? (colorScheme == .dark ? Self.darkGrey : Color(white: 0.9))
            : MenuBackground.track(colorScheme, theme)
    }

    /// The grey track in dark mode: on iPhone and iPad a step off the page's black (#2C2C2E), and on
    /// a Mac off its window's dark grey, as it was (Sawyer, December 2026).
    private static var darkGrey: Color {
        #if os(macOS)
        Color(white: 0.24)
        #else
        .platformSystemGray5
        #endif
    }

    /// Under the chosen option, framed like an outlined menu button, or in the option's own look.
    private var chosenFrame: some View {
        let chosenLook = look(selection)
        return HexagonEdgeRectangleShape()
            .fill(chosenLook?.fill ?? MenuBackground.color(colorScheme))
            // Its edge under the middle of the outline, or a hairline of a black fill shows
            // round a white outline.
            .padding(0.75 * scale)
            .overlay(
                HexagonEdgeRectangleShape()
                    .stroke(chosenLook?.outline ?? theme.accent, lineWidth: 1.5 * scale)
                    .padding(0.75 * scale))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func segment(_ option: Value) -> some View {
        let isChosen = option == selection
        let words = look(option)?.words ?? theme.words(in: colorScheme)
        return Button {
            selection = option
        } label: {
            // As wide as the option's name in the chosen one's heavier type, chosen or not, so
            // that choosing it does not widen it and push the others aside.
            name(option, weight: .semibold)
                .hidden()
                .overlay {
                    name(option, weight: isChosen ? .semibold : .medium)
                        .foregroundStyle(isChosen ? words : Color.secondary)
                }
                .padding(.horizontal, Self.height * scale / 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        // The menu's type does not grow with the text size: held, an option shows large.
        .accessibilityShowsLargeContentViewer { title(option) }
    }

    private func name(_ option: Value, weight: Font.Weight) -> some View {
        title(option)
            .font(.system(size: 17 * scale, weight: weight, design: .serif))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// How a `MenuPicker` draws its chosen option in place of the menu's own look: the frame's fill
/// and outline, and the option's name.
struct MenuPickerLook: Equatable {
    let fill: Color
    let outline: Color
    let words: Color

    /// A white piece: white, outlined and named in black, in light and dark mode alike.
    static let whitePiece = MenuPickerLook(fill: .white, outline: .black, words: .black)
    /// A black piece: black, outlined and named in white.
    static let blackPiece = MenuPickerLook(fill: .black, outline: .white, words: .white)
}

/// The chosen option's frame (the first subview) and the options side by side across the track
/// over it. The options are all the same width where the longest name fits in an equal share;
/// where it does not (a long name among four options on a phone), each as wide as its name and the
/// rest of the track shared out equally, so no name is squeezed while a short one has room to
/// spare. Names that do not fit at all give up width in proportion. The frame takes the chosen
/// option's place, and glides to the next one's in the animation that chose it.
private struct Segments: Layout {
    /// The option the frame is under.
    let chosen: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.dropFirst().map { $0.sizeThatFits(.unspecified) }
        return CGSize(
            width: proposal.width ?? ideal.reduce(0) { $0 + $1.width },
            height: proposal.height ?? ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let options = subviews.dropFirst()
        let ideal = options.map { $0.sizeThatFits(.unspecified).width }
        var places: [CGRect] = []
        var x = bounds.minX
        for width in Self.widths(ideal: ideal, across: bounds.width) {
            places.append(CGRect(x: x, y: bounds.minY, width: width, height: bounds.height))
            x += width
        }
        for (option, place) in zip(options, places) {
            option.place(at: place.origin, proposal: ProposedViewSize(place.size))
        }
        let framed = places.indices.contains(chosen)
            ? places[chosen] : CGRect(origin: bounds.origin, size: .zero)
        subviews.first?.place(at: framed.origin, proposal: ProposedViewSize(framed.size))
    }

    static func widths(ideal: [CGFloat], across width: CGFloat) -> [CGFloat] {
        guard let longest = ideal.max(), longest > 0 else { return ideal }
        let count = CGFloat(ideal.count)
        if longest * count <= width {
            return ideal.map { _ in width / count }
        }
        let total = ideal.reduce(0, +)
        if total <= width {
            return ideal.map { $0 + (width - total) / count }
        }
        return ideal.map { $0 * width / total }
    }
}
