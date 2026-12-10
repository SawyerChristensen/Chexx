import HexChessUI
import SwiftUI

/// The way back a page and the way on, at the foot of the book level with the page numbers and in
/// line with the outer edges of the text, as Books shows arrows at the sides of a page: they tell a
/// reader new to the tab that its pages turn, and turn them for one who would rather tap than
/// swipe. At the first page there is no way back, at the last no way on.
///
/// On the Mac they are a pair in the window's toolbar instead, back and on side by side as Safari
/// has them, and greyed out where there is nowhere to go (`LearnBook`). On an iPhone Duo, whose
/// bars run down the side of the screen, each is a `TurnButton` of the column beside the tab rail,
/// under the table of contents, greyed out in the same way.
struct TurnButtons: View {
    let geometry: BookGeometry
    /// The first page on screen.
    let bookmark: Int
    /// Asks the reader to turn to a page, as the table of contents does.
    let turn: (RulesPage) -> Void

    var body: some View {
        #if os(macOS)
        ControlGroup {
            button(.back)
            button(.on)
        }
        .controlGroupStyle(.navigation)
        #else
        // Clear of the screen's rounded corners and an iPad window's resize handle.
        let slots = geometry.slots
        let leading = (slots.first?.minX ?? 0) - TurnButton.inset
        let trailing = (slots.last?.maxX ?? geometry.size.width) + TurnButton.inset
        HStack(spacing: 0) {
            button(.back)
            Spacer(minLength: 0)
            button(.on)
        }
        .frame(width: max(trailing - leading, 2 * TurnButton.size))
        .padding(.leading, leading)
        // Level with the page numbers at the foot of the pages (`RulesPageView`).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .offset(y: TurnButton.size / 2 - BookGeometry.bottomMargin - 10)
        #endif
    }

    private func button(_ way: TurnButton.Way) -> TurnButton {
        TurnButton(way: way, geometry: geometry, bookmark: bookmark, turn: turn)
    }
}

/// The way back a page or the way on: one of `TurnButtons`, or on an iPhone Duo a button of the
/// column beside the tab rail by itself (`LearnBook`), drawn in the column's glass.
///
/// They are the book's arrow keys too, on an iPad and a Mac: the left arrow is the button on the left,
/// the way back, or in Arabic and Hebrew, whose books open from the right, the way on. Keys of the
/// buttons rather than of the reader, which would have to hold the keyboard's focus to hear them.
struct TurnButton: View {
    enum Way {
        case back, on
    }

    let way: Way
    let geometry: BookGeometry
    /// The first page on screen.
    let bookmark: Int
    /// Asks the reader to turn to a page, as the table of contents does.
    let turn: (RulesPage) -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    #if !os(macOS)
    /// In the column beside an iPhone Duo's tab rail (`TopBarItem`), not at the foot of the pages.
    @Environment(\.topBarIsInGlass) private var isInColumn
    #endif

    var body: some View {
        let page = firstPage.flatMap(RulesPage.init(rawValue:))
        let button = Button {
            if let page { turn(page) }
        } label: {
            label
        }
        .keyboardShortcut(arrowKey, modifiers: [])
        #if os(macOS)
        button
            .help(title)
            .disabled(page == nil)
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
        #else
        styled(button, leadsNowhere: page == nil)
            .disabled(page == nil)
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
        #endif
    }

    /// Wide and tall enough for a finger, though the chevron is small.
    static let size: CGFloat = 44
    /// How far a button at the foot of the pages reaches past the text, so that the chevron in its
    /// middle, some 12 points wide, lines up with the text's edge.
    static let inset: CGFloat = (size - 12) / 2

    private var step: Int { way == .back ? -1 : 1 }

    /// The first page on screen after the turn: on the Mac a page on or back (`BookReader`),
    /// elsewhere a screen, as a leaf turns.
    private var firstPage: Int? {
        #if os(macOS)
        geometry.firstPage(sliding: step, from: bookmark)
        #else
        geometry.firstPage(turning: step, from: bookmark)
        #endif
    }

    private var systemName: String { way == .back ? "chevron.backward" : "chevron.forward" }
    private var title: LocalizedStringKey { way == .back ? "Previous Page" : "Next Page" }
    private var identifier: String { way == .back ? A11y.Learn.previousPage : A11y.Learn.nextPage }

    private var arrowKey: KeyEquivalent {
        let isRightToLeft = layoutDirection == .rightToLeft
        return (way == .back) != isRightToLeft ? .leftArrow : .rightArrow
    }

    @ViewBuilder
    private var label: some View {
        #if os(macOS)
        Label(title, systemImage: systemName)
        #else
        if isInColumn {
            TopBarIcon(systemName: systemName)
        } else {
            Image(systemName: systemName)
                .font(.phone(.body, weight: .semibold))
                .frame(width: Self.size, height: Self.size)
                .contentShape(Rectangle())
        }
        #endif
    }

    #if !os(macOS)
    /// In the column, the system's toolbar button, greyed out where there is nowhere to go and
    /// always there, so that the column keeps its shape. At the foot of the pages, a bare chevron in
    /// the accent colour, gone where there is nowhere to go.
    @ViewBuilder
    private func styled(_ button: some View, leadsNowhere: Bool) -> some View {
        if isInColumn {
            button
                .crossPlatformHoverEffect()
        } else {
            button
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .crossPlatformHoverEffect()
                .opacity(leadsNowhere ? 0 : 1)
                // Nor does VoiceOver come upon it.
                .accessibilityHidden(leadsNowhere)
                .animation(.smooth, value: leadsNowhere)
        }
    }
    #endif
}
