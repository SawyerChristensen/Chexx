import HexChessUI
import SwiftUI

/// The way back a page and the way on, at the foot of the book level with the page numbers and in
/// line with the outer edges of the text, as Books shows arrows at the sides of a page: they tell a
/// reader new to the tab that its pages turn, and turn them for one who would rather tap than
/// swipe. At the first page there is no way back, at the last no way on.
///
/// On the Mac they are a pair in the window's toolbar instead, back and on side by side as Safari
/// has them, and greyed out where there is nowhere to go (`LearnBook`).
///
/// They are the book's arrow keys too, on an iPad and a Mac: the left arrow is the button on the left,
/// the way back, or in Arabic and Hebrew, whose books open from the right, the way on. Keys of the
/// buttons rather than of the reader, which would have to hold the keyboard's focus to hear them.
struct TurnButtons: View {
    let geometry: BookGeometry
    /// The first page on screen.
    let bookmark: Int
    /// Asks the reader to turn to a page, as the table of contents does.
    let turn: (RulesPage) -> Void

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        #if os(macOS)
        ControlGroup {
            back
            on
        }
        .controlGroupStyle(.navigation)
        #else
        // Clear of the screen's rounded corners and an iPad window's resize handle.
        let slots = geometry.slots
        let leading = (slots.first?.minX ?? 0) - Self.inset
        let trailing = (slots.last?.maxX ?? geometry.size.width) + Self.inset
        HStack(spacing: 0) {
            back
            Spacer(minLength: 0)
            on
        }
        .frame(width: max(trailing - leading, 2 * Self.size))
        .padding(.leading, leading)
        // Level with the page numbers at the foot of the pages (`RulesPageView`).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .offset(y: Self.size / 2 - BookGeometry.bottomMargin - 10)
        #endif
    }

    private var back: some View {
        button(-1, systemName: "chevron.backward", label: "Previous Page", id: A11y.Learn.previousPage)
            .keyboardShortcut(isRightToLeft ? .rightArrow : .leftArrow, modifiers: [])
    }

    private var on: some View {
        button(1, systemName: "chevron.forward", label: "Next Page", id: A11y.Learn.nextPage)
            .keyboardShortcut(isRightToLeft ? .leftArrow : .rightArrow, modifiers: [])
    }

    private var isRightToLeft: Bool { layoutDirection == .rightToLeft }

    /// The first page on screen after `step` steps on, or back if negative: on the Mac a page at
    /// a time (`BookReader`), elsewhere a screen, as a leaf turns.
    private func firstPage(_ step: Int) -> Int? {
        #if os(macOS)
        geometry.firstPage(sliding: step, from: bookmark)
        #else
        geometry.firstPage(turning: step, from: bookmark)
        #endif
    }

    /// Wide and tall enough for a finger, though the chevron is small.
    private static let size: CGFloat = 44
    /// How far a button reaches past the text, so that the chevron in its middle, some 12 points
    /// wide, lines up with the text's edge.
    private static let inset: CGFloat = (size - 12) / 2

    private func button(_ step: Int, systemName: String, label: LocalizedStringKey, id: String) -> some View {
        let page = firstPage(step).flatMap(RulesPage.init(rawValue:))
        return Button {
            if let page { turn(page) }
        } label: {
            #if os(macOS)
            Label(label, systemImage: systemName)
            #else
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .frame(width: Self.size, height: Self.size)
                .contentShape(Rectangle())
            #endif
        }
        #if os(macOS)
        .help(label)
        #else
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .crossPlatformHoverEffect()
        .opacity(page == nil ? 0 : 1)
        // Nor does VoiceOver come upon it.
        .accessibilityHidden(page == nil)
        .animation(.smooth, value: page == nil)
        #endif
        .disabled(page == nil)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
