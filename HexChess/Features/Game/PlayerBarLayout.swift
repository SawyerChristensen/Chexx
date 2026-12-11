import SwiftUI

/// Lays out a `PlayerBar`: the row of the picture and the words, and what the game says of the
/// player (`PlayerNote`) at its right, as chess.com has a clock, where the name fits whole beside
/// it. Where it does not, the note goes toward the corner of the board's frame next to the bar,
/// which the hexagon leaves empty, at the right, taking no room and moving nothing, and the name
/// has the bar's whole width (Sawyer, December 2026: the note cut long names short; a name that
/// fits keeps it beside it). Each bar decides for itself. Over the player's bar it is against the
/// bar. Under the opponent's it is just under the name, beside the rating and what they have
/// taken, which are at the left, so that it reaches no further down than it must (Sawyer,
/// December 2026: right under the bar it stood too low); where that line leaves no room for it, it
/// is under the bar.
///
/// The note keeps the room of the turn's note and of check whether they show or not
/// (`PlayerNote`), so the note stays where it is from move to move, and the bar is laid out by that
/// room alone. A wider note, a draw offered or the score at the end, stays where the room is and
/// takes only what more the words beside it leave, so the name keeps its room (Sawyer, December
/// 2026: at a resignation the note jumped to the corner, or cut the name shorter).
///
/// In the narrow panel beside a board (an iPhone Duo open) there is no such corner, but there is
/// room over and under the bars: where the name does not fit beside the note, the bar is a line
/// taller and the note is in it at the right, under the opponent's name and over the player's
/// (`growsForNote`; Sawyer, December 2026: the CPU's name was cut short at "Medi...").
///
/// Its subviews are the row; the name alone and the line under it alone, drawn nowhere, which say
/// how long and how tall they are; and the note. The row is the picture and, in the middle of the
/// bar up and down, the name over that line, `lineSpacing` apart.
nonisolated struct PlayerBarLayout: Layout {
    /// Which side of the bar the board is on.
    let boardEdge: VerticalEdge
    /// The note may go to the board's corner: not in the column beside a board, which has none
    /// under its bars.
    let noteMayMove: Bool
    /// Where the name does not fit beside the note, the bar is taller by the note's height, and the
    /// note is in that room: under the row for the opponent, over it for the player. The bar is
    /// then as tall as it needs, not as it is offered.
    var growsForNote = false
    /// The bar's height with its note beside the name: the row's room.
    var rowHeight: CGFloat = 0
    /// How far into the row the name begins: the picture and the gap after it.
    let beforeName: CGFloat
    /// Between the name and the line under it.
    let lineSpacing: CGFloat

    /// Between the name and the note beside it.
    private static let gap: CGFloat = 6
    /// Between the player's bar's frame and the note over it: none, since the frame has room of its
    /// own over the words.
    private static let cornerGap: CGFloat = 0
    /// Between the opponent's name and the note under it (Sawyer, December 2026: at 2 it stood a
    /// little too close).
    private static let underName: CGFloat = 6
    /// The widest the note in the board's corner may be, for each point of the bar's width: as wide
    /// as the corner is empty at its height on a phone, the narrowest board for its bar. Words
    /// longer than that shrink, or wrap.
    private static let cornerShare: CGFloat = 0.36

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 4 else { return .zero }
        let row = subviews[0].sizeThatFits(.unspecified)
        let note = subviews[3].sizeThatFits(.unspecified)
        let width = proposal.width ?? row.width + Self.gap + note.width
        if growsForNote {
            let name = subviews[1].sizeThatFits(.unspecified)
            let grows = !fits(name.width, note.width, inWidth: width)
            return CGSize(width: width, height: rowHeight + (grows ? note.height : 0))
        }
        return CGSize(width: width, height: proposal.height ?? max(row.height, note.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let row = subviews[0], name = subviews[1], underName = subviews[2], note = subviews[3]
        // The note's room, not the note: what the bar is laid out by.
        let noteSize = note.sizeThatFits(.unspecified)
        let nameSize = name.sizeThatFits(.unspecified)
        let underSize = underName.sizeThatFits(.unspecified)
        name.place(at: bounds.origin, proposal: .unspecified)
        underName.place(at: bounds.origin, proposal: .unspecified)
        let fitsBeside = fits(nameSize.width, noteSize.width, in: bounds)
        if growsForNote, !fitsBeside {
            placeInOwnLine(row: row, note: note, noteSize: noteSize, in: bounds)
            return
        }
        if fitsBeside || !noteMayMove {
            row.place(
                at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(
                    width: max(0, bounds.width - noteSize.width - Self.gap), height: bounds.height))
            // A wider note takes what room the name and the line under it leave, and no more.
            let words = max(nameSize.width, underSize.width)
            let fitted = note.sizeThatFits(ProposedViewSize(
                width: max(noteSize.width, bounds.width - beforeName - words - Self.gap), height: nil))
            note.place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing,
                proposal: ProposedViewSize(fitted))
            return
        }
        row.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
        let corner = bounds.width * Self.cornerShare
        guard boardEdge == .bottom else {
            let fitted = note.sizeThatFits(ProposedViewSize(width: corner, height: nil))
            note.place(
                at: CGPoint(x: bounds.maxX, y: bounds.minY - Self.cornerGap), anchor: .bottomTrailing,
                proposal: ProposedViewSize(fitted))
            return
        }
        // Just under the name, if the line under it leaves room; else under the bar. Its room says
        // which, so a wider note later stays there, taking what the line leaves.
        let room = note.sizeThatFits(ProposedViewSize(width: min(noteSize.width, corner), height: nil))
        var top = bounds.maxY, offered = corner
        if fits(underSize.width, room.width, in: bounds) {
            let words = nameSize.height + (underSize.height > 0 ? lineSpacing + underSize.height : 0)
            top = min(top, bounds.midY - words / 2 + nameSize.height + Self.underName)
            offered = max(room.width, min(corner, bounds.width - beforeName - underSize.width - Self.gap))
        }
        let fitted = note.sizeThatFits(ProposedViewSize(width: offered, height: nil))
        note.place(
            at: CGPoint(x: bounds.maxX, y: top), anchor: .topTrailing, proposal: ProposedViewSize(fitted))
    }

    /// The row in its own room and the note in the line the bar grew by, at the right: under the
    /// row for the opponent, over it for the player. A note taller than its room (a draw offered,
    /// over two lines) reaches out of the bar, away from the row.
    private func placeInOwnLine(row: LayoutSubview, note: LayoutSubview, noteSize: CGSize, in bounds: CGRect) {
        let noteOver = boardEdge == .top
        let rowMiddle = noteOver ? bounds.maxY - rowHeight / 2 : bounds.minY + rowHeight / 2
        row.place(
            at: CGPoint(x: bounds.minX, y: rowMiddle), anchor: .leading,
            proposal: ProposedViewSize(width: bounds.width, height: rowHeight))
        let fitted = note.sizeThatFits(ProposedViewSize(
            width: max(noteSize.width, bounds.width - beforeName), height: nil))
        note.place(
            at: CGPoint(x: bounds.maxX, y: noteOver ? bounds.minY + noteSize.height : bounds.minY + rowHeight),
            anchor: noteOver ? .bottomTrailing : .topTrailing, proposal: ProposedViewSize(fitted))
    }

    /// Words `width` wide fit beside a note `noteWidth` wide, after the picture. Half a point spare
    /// for the words' fractional widths.
    private func fits(_ width: CGFloat, _ noteWidth: CGFloat, in bounds: CGRect) -> Bool {
        fits(width, noteWidth, inWidth: bounds.width)
    }

    private func fits(_ width: CGFloat, _ noteWidth: CGFloat, inWidth barWidth: CGFloat) -> Bool {
        beforeName + width + Self.gap + noteWidth <= barWidth + 0.5
    }
}
