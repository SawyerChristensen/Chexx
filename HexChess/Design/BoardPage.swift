import HexChessCore
import SwiftUI

/// A board and what goes with it, under a tab's top bar on the home screen's background: the
/// Puzzles tab and a game are both one. Where the space is wide (a Mac window, an iPad on its side)
/// or partly folded, the heading and the footer are a column beside the board (`BoardPageLayout`).
/// Where it stands upright, the heading is over the board and the footer under it, with equal gaps
/// between them and the bars. They are the same views either way, and glide from one place to the
/// other as the space changes (`BoardPageLayout`).
///
/// The page is the same five parts in that order in every arrangement: `above`, the heading, the
/// board, the footer and `below`, the first two the mirror of the last two (a game's moves over the
/// opponent's bar, and its step buttons under the player's). A builder that gave a part other views
/// in another arrangement would have them fade out and in where the rest glide: give the layout
/// the choice of where they go instead (Sawyer, December 2026: the player's bar and the step
/// buttons were built one way in the Mac's panel and another elsewhere, and only the opponent's
/// bar glided between them).
///
/// Where the system's bars run down the side of the screen (an iPhone Duo), nothing is drawn along
/// its top and bottom: the board may go to within a tile's radius of those edges, and what stands
/// over and under it keeps a margin from them (`gapOutside`).
struct BoardPage<Board: View, Above: View, Heading: View, Footer: View, Below: View>: View {
    private let shape: BoardShape
    private let board: Board
    private let above: Above
    private let heading: Heading
    private let footer: (BoardPageArrangement) -> Footer
    private let below: Below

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
    ///     of the column where it is wide, and under the heading in a game's panel (its moves).
    ///   - hugsBoard: The board is in the middle of the screen, the heading and the footer are
    ///     against it, as a game's player bars are, `above` is a bar across the space, half way
    ///     between the top bar and the heading, and `below` half way between the footer and the
    ///     bottom of the space (`BoardPageLayout`).
    ///   - heading: Over the board, or at the top of the column.
    ///   - footer: Under the board, or under the heading in the column.
    ///   - below: The mirror of `above`: under the footer, at the foot of the column, and over the
    ///     footer in a game's panel (its step buttons).
    init(
        shape: BoardShape,
        aboveHeight: CGFloat = 0,
        hugsBoard: Bool = false,
        @ViewBuilder board: () -> Board,
        @ViewBuilder above: () -> Above,
        @ViewBuilder heading: () -> Heading,
        @ViewBuilder footer: @escaping (BoardPageArrangement) -> Footer,
        @ViewBuilder below: () -> Below
    ) {
        self.shape = shape
        self.aboveHeight = aboveHeight
        self.hugsBoard = hugsBoard
        self.board = board()
        self.above = above()
        self.heading = heading()
        self.footer = footer
        self.below = below()
    }

    /// The height of `above`, which the gaps over the heading and under the footer keep clear.
    private let aboveHeight: CGFloat
    private let hugsBoard: Bool

    /// The least gap over the heading and under the footer: room for `above` and a margin round it.
    /// Under a top bar and over a tab bar a little is enough. Where the bars run down the side (an
    /// iPhone Duo closed), the space runs to the screen's edges, and the margin is from them: at 8
    /// points the Puzzles tab's streak all but touched the top edge (Sawyer, December 2026).
    private var gapOutside: CGFloat {
        if aboveHeight > 0 { return aboveHeight + 16 }
        return hasVerticalBar ? Self.screenEdgeMargin : 8
    }

    /// From the screen's top and bottom edges, where nothing else is drawn there.
    private static var screenEdgeMargin: CGFloat { 28 }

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
            // Where the space is clear of the bars, those insets are how far the screen goes on
            // past it, which says where the screen's middle is.
            let layout = BoardPageLayout(
                size: space.size, safe: safe, fold: band, board: shape, gapOutside: gapOutside,
                hugsBoard: hugsBoard, bars: hasVerticalBar ? EdgeInsets() : space.safeAreaInsets)
            // The same five parts in every arrangement, each one view whatever its builder gave
            // (none, for no `above` or `below`), so that they glide from one arrangement to the
            // next rather than being built anew in it.
            layout {
                VStack(spacing: BoardPageLayout.spacing) { above }
                VStack(spacing: BoardPageLayout.spacing) { heading }
                VStack(spacing: BoardPageLayout.spacing) { board }
                VStack(spacing: BoardPageLayout.spacing) { footer(layout.arrangement) }
                VStack(spacing: BoardPageLayout.spacing) { below }
            }
            .environment(\.boardPageArrangement, layout.arrangement)
            // Widening, turning, folding and unfolding, once the page is up: from one arrangement
            // to the next, as the Play tab does. While the page opens, everything goes straight
            // to its place: on an iPhone Duo the space settles over the first few passes, and it
            // would slide there.
            .animation(glidesOnFolding ? .smooth : nil, value: Self.posture(layout, fold: band, in: space.size))
            .transaction(value: layout) { if !glidesOnFolding { $0.animation = nil } }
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

    /// What a change of glides: the page upright, wide, or partly folded.
    private nonisolated enum Posture: Equatable {
        case upright, wide
        /// Folded down the screen (an iPhone Duo held like a book), or across it.
        case folded(down: Bool)
    }

    private static func posture(_ layout: BoardPageLayout, fold band: CGRect?, in size: CGSize) -> Posture {
        if let fold = band.flatMap({ MenuFold(band: $0, in: size) }) { return .folded(down: fold.isVertical) }
        return layout.beside == nil ? .upright : .wide
    }
}

extension BoardPage where Above == EmptyView, Below == EmptyView {
    init(
        shape: BoardShape,
        @ViewBuilder board: () -> Board,
        @ViewBuilder heading: () -> Heading,
        @ViewBuilder footer: @escaping (BoardPageArrangement) -> Footer
    ) {
        self.init(
            shape: shape, board: board, above: { EmptyView() }, heading: heading, footer: footer,
            below: { EmptyView() })
    }
}

/// Where a `BoardPage`'s footer is: in the column beside the board, under it, or at the foot of a
/// game's panel. Not nested in `BoardPage`, whose footer's type would then depend on itself.
nonisolated enum BoardPageArrangement: Equatable {
    case column, stacked
    /// A game beside its board, where the room beside it is wide (a Mac window, an iPad on its
    /// side): a panel as tall as the board, as a desktop chess app has: the heading at its top and
    /// the footer at its foot, `above` under the one (the moves) and `below` over the other (the
    /// step buttons), all a size larger than a phone's (`BoardPageLayout`).
    /// A phone's column there stood small and squeezed in the middle of the room (Sawyer, December
    /// 2026).
    case panel
    /// The same panel where the room beside the board is narrow (an iPhone Duo open, flat or like
    /// a book), at the column's sizes: in a column, the two players' bars stood together in the
    /// middle of the screen, and the moves were a strip over them (Sawyer, December 2026).
    case narrowPanel

    /// A game's panel, of either size, with its moves listed down it (`MoveList`).
    var isPanel: Bool { self == .panel || self == .narrowPanel }

    /// Beside the board, where the room is narrow: the column's sizes.
    var isNarrow: Bool { self == .column || self == .narrowPanel }
}

extension EnvironmentValues {
    /// Where the parts of the `BoardPage` a view is in are: under the board's own width, in the
    /// narrower column beside it, which has margins of its own, or in a game's panel.
    @Entry var boardPageArrangement = BoardPageArrangement.stacked
}
