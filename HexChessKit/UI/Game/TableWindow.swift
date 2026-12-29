import SwiftUI

/// The window Messages gives a game, and what the system keeps of it. Across is measured from the
/// window's own leading edge, whatever the system has at its sides; down, from the top of its safe
/// area, or `lift` over that.
public struct TableWindow: Equatable, Sendable {
    /// As wide as the window, and as tall as its safe area, with `lift` at either end.
    public let size: CGSize
    /// The window's safe area, less `lift` over and under it.
    public let insets: EdgeInsets
    /// How far over the safe area everything starts, and how far under it ends: only in the small
    /// window an iPhone Duo's open screen has over the conversation. That one keeps clear at its top
    /// and its foot what its round corners take, though nothing in it comes near them, and it has
    /// little height to give: with less of it kept, the board is a tile wider.
    public let lift: CGFloat
    /// How far down the window what the system has at its side reaches. On an iPhone Duo that is
    /// the camera, the clock and the battery, in a column down one side which is empty under them:
    /// nothing in the keyboard's place, where they are over the window. All the way down where the
    /// system does not say.
    public let columnDepth: CGFloat
    /// The height of the screen the window is on.
    public let screenHeight: CGFloat

    /// - Parameters:
    ///   - space: The window less its safe area.
    ///   - columnDepth: From the window's top edge. Nil where the system does not say.
    public init(space: CGSize, insets: EdgeInsets, columnDepth: CGFloat?, screenHeight: CGFloat) {
        let isSmall = insets.top > Self.sheetTop && insets.top + space.height + insets.bottom < Self.tallestSmall
        lift = isSmall ? min(insets.top - Self.sheetTop, insets.bottom) : 0
        size = CGSize(width: space.width + insets.leading + insets.trailing, height: space.height + 2 * lift)
        self.insets = EdgeInsets(
            top: insets.top - lift, leading: insets.leading, bottom: insets.bottom - lift, trailing: insets.trailing)
        self.columnDepth = columnDepth.map { [insets = self.insets] in max(0, $0 - insets.top) } ?? .infinity
        self.screenHeight = screenHeight
    }

    /// What Messages keeps clear at the top of a window that comes up the screen, for its grabber.
    private static let sheetTop: CGFloat = 20
    /// The small window is 572 points tall.
    private static let tallestSmall: CGFloat = 640

    /// Whether this is the small window over the conversation.
    public var isSmall: Bool { lift > 0 }

    /// The window's whole height, the safe area over and under `size` included.
    public var wholeHeight: CGFloat { insets.top + size.height + insets.bottom }

    /// From one side of the window to the other.
    public struct Span: Equatable, Sendable {
        public let start: CGFloat
        public let end: CGFloat

        public init(start: CGFloat, end: CGFloat) {
            self.start = start
            self.end = max(start, end)
        }

        public var width: CGFloat { end - start }
        public var middle: CGFloat { (start + end) / 2 }
    }

    public var whole: Span { Span(start: 0, end: size.width) }
    /// Clear of what the system has at the sides.
    public var clear: Span { Span(start: insets.leading, end: size.width - insets.trailing) }

    /// What is free for something whose top is `y` down: the whole width once under what the system
    /// has at the side.
    public func span(from y: CGFloat) -> Span { y >= columnDepth ? whole : clear }

    /// In the middle of the window where something `width` wide, its top `y` down, is clear of the
    /// system's column there; else in the middle of what is clear.
    public func middle(for width: CGFloat, from y: CGFloat) -> CGFloat {
        let free = span(from: y), start = whole.middle - width / 2
        return start >= free.start && start + width <= free.end ? whole.middle : free.middle
    }
}
