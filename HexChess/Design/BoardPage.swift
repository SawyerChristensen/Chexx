import HexChessCore
import SwiftUI

/// A board and what goes with it, under a tab's top bar on the home screen's background: the
/// Puzzles tab and a game are both one. Where the space is wide (a Mac window, an iPad on its side)
/// or partly folded, the heading and the footer are a column beside the board (`BoardPageLayout`).
/// Where it stands upright, the heading is over the board and the footer under it, with equal gaps
/// between them and the bars.
///
/// Where the system's bars run down the side of the screen (an iPhone Duo), nothing is drawn along
/// its top and bottom: the board may go to within a tile's radius of those edges.
struct BoardPage<Board: View, Above: View, Heading: View, Footer: View>: View {
    private let shape: BoardShape
    private let board: Board
    private let above: Above
    private let heading: Heading
    private let footer: (BoardPageArrangement) -> Footer

    #if canImport(UIKit)
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    #else
    private let hasVerticalBar = false
    #endif
    /// A change of posture (`posture(_:in:)`) is the device folding, not the page opening.
    @State private var glidesOnFolding = false

    /// - Parameters:
    ///   - shape: The board's shape, which says how large it can be drawn.
    ///   - above: Over the heading, half way between it and the top bar, in a band of its own
    ///     height that is left empty under the footer too, so the board stays centred; at the top
    ///     of the column where it is wide (a game's moves).
    ///   - heading: Over the board, or at the top of the column.
    ///   - footer: Under the board, or under the heading in the column.
    init(
        shape: BoardShape,
        aboveHeight: CGFloat = 0,
        @ViewBuilder board: () -> Board,
        @ViewBuilder above: () -> Above,
        @ViewBuilder heading: () -> Heading,
        @ViewBuilder footer: @escaping (BoardPageArrangement) -> Footer
    ) {
        self.shape = shape
        self.aboveHeight = aboveHeight
        self.board = board()
        self.above = above()
        self.heading = heading()
        self.footer = footer
    }

    /// The height of `above`, which the gaps over the heading and under the footer keep clear.
    private let aboveHeight: CGFloat

    /// The least gap over the heading and under the footer: room for `above` and a margin round it.
    private var gapOutside: CGFloat { aboveHeight > 0 ? aboveHeight + 16 : 8 }

    var body: some View {
        GeometryReader { space in
            // What of the space is clear of the screen's edges, where it runs on under them. Only
            // where the bars are down the side does it: elsewhere it is already clear of them, and
            // the insets it reports are the bars' all the same (iOS 27, under the top bar and over
            // the tab bar), which would leave their height empty a second time.
            let insets = hasVerticalBar ? space.safeAreaInsets : EdgeInsets()
            let safe = CGRect(
                x: 0, y: insets.top, width: space.size.width,
                height: max(0, space.size.height - insets.top - insets.bottom))
            let band = MenuFold.band(in: space)
            if let layout = BoardPageLayout(size: space.size, safe: safe, fold: band, board: shape) {
                // The board and the column are placed from the space's corner, so a fold lines up
                // with the screen's.
                ZStack {
                    board
                        .placed(at: layout.board)
                    VStack(spacing: 16) {
                        above
                        heading
                        footer(.column)
                    }
                    .placed(at: layout.column)
                }
                .frame(width: space.size.width, height: space.size.height)
                // Folding and unfolding, once the page is up: from one place to the next. While the
                // page opens, the board goes straight to its place: on an iPhone Duo the space
                // settles over the first few passes, and it would slide there. After that, any
                // other change of the space (an iPad turning) moves it as the system does.
                .animation(glidesOnFolding ? .smooth : nil, value: Self.posture(band, in: space.size))
                .transaction(value: layout) { if !glidesOnFolding { $0.animation = nil } }
            } else {
                // `above` takes no room of its own: it sits in the middle of the gap over the heading,
                // which is kept tall enough for it, and the gap under the footer as tall again.
                VStack(spacing: 0) {
                    // The page's width: a spacer has none of its own.
                    Spacer(minLength: gapOutside)
                        .overlay { above.frame(width: space.size.width) }
                    heading
                    Spacer(minLength: 8)
                    board
                    Spacer(minLength: 8)
                    footer(.stacked)
                    Spacer(minLength: gapOutside)
                }
                .padding(.top, insets.top)
                .padding(.bottom, insets.bottom)
            }
        }
        .ignoresSafeArea(.container, edges: hasVerticalBar ? .vertical : [])
        #if canImport(UIKit)
        .readsVerticalBar($hasVerticalBar)
        #endif
        .task {
            // The fold is only known a pass or two after the page opens, and that looks like the
            // device folding: so a change of posture glides only from a moment after.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            glidesOnFolding = true
        }
        .onDisappear { glidesOnFolding = false }
    }

    /// Flat (nil), or partly folded down the screen (true) or across it (false).
    private static func posture(_ band: CGRect?, in size: CGSize) -> Bool? {
        band.flatMap { MenuFold(band: $0, in: size) }?.isVertical
    }
}

extension BoardPage where Above == EmptyView {
    init(
        shape: BoardShape,
        @ViewBuilder board: () -> Board,
        @ViewBuilder heading: () -> Heading,
        @ViewBuilder footer: @escaping (BoardPageArrangement) -> Footer
    ) {
        self.init(shape: shape, board: board, above: { EmptyView() }, heading: heading, footer: footer)
    }
}

/// Where a `BoardPage`'s footer is: in the column beside the board, or under it. Not nested in
/// `BoardPage`, whose footer's type would then depend on itself.
enum BoardPageArrangement {
    case column, stacked
}
