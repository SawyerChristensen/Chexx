import HexChessUI
import SwiftUI

/// A choice of one among a few, in the menu's own look: the options in the menu's serif on a pale
/// hexagon-ended track, the chosen one framed like an outlined menu button, sliding to the next
/// choice. Used in place of a segmented `Picker`, whose system type stays small beside the
/// menu's buttons and does not grow with `menuScale`.
///
/// The control is one accessibility element holding a button per option, the chosen one marked
/// selected; the identifier goes on the whole control (UI tests find an option by its position).
struct MenuPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> Text

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Namespace private var chosen

    /// The track's height on a phone.
    static var height: CGFloat { 44 }

    var body: some View {
        Segments {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(3 * scale)
        .frame(height: Self.height * scale)
        .background {
            HexagonEdgeRectangleShape().fill(MenuBackground.track(colorScheme, theme))
        }
        .accessibilityElement(children: .contain)
    }

    private func segment(_ option: Value) -> some View {
        let isChosen = option == selection
        return Button {
            withAnimation(.snappy(duration: 0.25)) { selection = option }
        } label: {
            title(option)
                .font(.system(
                    size: 17 * scale, weight: isChosen ? .semibold : .medium, design: .serif))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(
                    isChosen ? theme.words(in: colorScheme) : Color.secondary)
                .padding(.horizontal, Self.height * scale / 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if isChosen {
                        HexagonEdgeRectangleShape()
                            .fill(MenuBackground.color(colorScheme))
                            .overlay(
                                HexagonEdgeRectangleShape()
                                    .stroke(theme.accent, lineWidth: 1.5 * scale)
                                    .padding(0.75 * scale))
                            .matchedGeometryEffect(id: "chosen", in: chosen)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The options side by side across the track, all the same width where the longest name fits in
/// an equal share; where it does not (Extra Hard among four levels on a phone), each as wide as its
/// name and the rest of the track shared out equally, so no name is squeezed while a short one
/// has room to spare. Names that do not fit at all give up width in proportion.
private struct Segments: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(
            width: proposal.width ?? ideal.reduce(0) { $0 + $1.width },
            height: proposal.height ?? ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        var x = bounds.minX
        for (subview, width) in zip(subviews, Self.widths(ideal: ideal, across: bounds.width)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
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
