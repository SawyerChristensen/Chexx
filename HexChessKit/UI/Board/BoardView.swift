import HexChessCore
import SwiftUI

/// A game's board. Shows the game it is given and reports the moves the player asks for; whoever
/// owns the game plays them and passes the new one in. Holds no game state of its own.
public struct BoardView: View {
    private let game: Game
    private let orientation: Side
    private let movable: Set<Side>
    private let showsLegalMoves: Bool
    private let showsLastMove: Bool
    private let showsCoordinates: Bool
    private let lowMotion: Bool
    private let onPickUp: (Cell?) -> Void
    private let onMove: (Move) -> Void

    @State private var interaction = BoardInteraction()
    @State private var promotion: [Move] = []
    @State private var refusals = 0
    @State private var drag = DragTracker()
    @State private var frameRate = FrameRateRequest()
    /// Between a press and its release. Cleared before SwiftUI clears `isTouching`, unless the
    /// system took the touch away.
    @State private var isPressed = false
    @GestureState private var isTouching = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dragMeter) private var meter
    @Environment(\.appTheme) private var theme

    /// - Parameters:
    ///   - orientation: The side at the bottom.
    ///   - movable: The sides whose pieces may be picked up, when it is their turn.
    ///   - showsLegalMoves: Whether to light up where a picked-up piece can go.
    ///   - showsLastMove: Whether the tile the last move left and the one it went to are tinted.
    ///   - showsCoordinates: Whether the edge tiles carry their file's letter and rank's number.
    ///   - lowMotion: As well as the system's own setting.
    ///   - onPickUp: Called with the piece's tile, or nil when it is put down.
    ///   - onMove: Called with a legal move.
    public init(
        game: Game, orientation: Side = .white, movable: Set<Side> = [.white, .black],
        showsLegalMoves: Bool = true, showsLastMove: Bool = true, showsCoordinates: Bool = false,
        lowMotion: Bool = false,
        onPickUp: @escaping (Cell?) -> Void = { _ in }, onMove: @escaping (Move) -> Void
    ) {
        self.game = game
        self.orientation = orientation
        self.movable = movable
        self.showsLegalMoves = showsLegalMoves
        self.showsLastMove = showsLastMove
        self.showsCoordinates = showsCoordinates
        self.lowMotion = lowMotion
        self.onPickUp = onPickUp
        self.onMove = onMove
    }

    /// The size to draw a board of `shape` at, as large as fits in `space` with no tile nearer
    /// than a tile's radius to any of its edges. The board keeps that much clear at its sides
    /// itself; this leaves it above and below too.
    public static func size(of shape: BoardShape, clearOfEdgesIn space: CGSize) -> CGSize {
        BoardLayout.size(of: shape, clearOfEdgesIn: space)
    }

    /// How far past a board drawn `width` wide its files' letters reach, under it for White and
    /// over it for Black, which whatever is put there keeps clear of (`showsCoordinates`).
    public static func roomForCoordinates(beside shape: BoardShape, width: CGFloat) -> CGFloat {
        BoardLayout(shape, fitting: CGSize(width: width, height: .greatestFiniteMagnitude)).radius
            * BoardCoordinates.overflow
    }

    public var body: some View {
        GeometryReader { space in
            let layout = BoardLayout(game.board, fitting: space.size)
            ZStack {
                Group {
                    turnedBoard(layout)
                    BoardAccessibility(
                        game: game, layout: layout, orientation: orientation, selected: interaction.selected,
                        touch: touch)
                }
                .neverMirrored()
                // Its words go the language's way, as the rest of the app's do.
                if !promotion.isEmpty { promotionPicker }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .position(x: space.size.width / 2, y: space.size.height / 2)
        }
        .aspectRatio(BoardLayout.aspectRatio(of: game.board), contentMode: .fit)
        .onChange(of: game.position) { putDown() }
        // Nothing stays picked up on a board that takes no moves: one that has just been stepped
        // back to an earlier move may show the very position it showed before.
        .onChange(of: movable) { if movable.isEmpty { putDown() } }
        .onChange(of: interaction.selected) { onPickUp(interaction.selected) }
        .onChange(of: isTouching) {
            frameRate.set(active: isTouching)
            if !isTouching && isPressed { cancelTouch() }
        }
        .onDisappear { frameRate.set(active: false) }
        .sensoryFeedback(.error, trigger: refusals)
    }

    // MARK: - Drawing

    private func turnedBoard(_ layout: BoardLayout) -> some View {
        let turn = orientation == .white ? Angle.zero : .degrees(180)
        return ZStack {
            BoardTiles(board: game.board, layout: layout)
            BoardTint(tiles: lastMoveTiles, color: theme.lastMove, layout: layout)
            if showsCoordinates {
                BoardCoordinates(board: game.board, layout: layout, turn: turn, reducesMotion: reducesMotion)
                    // They go at once: faded out while the board moved, they stood where it had
                    // been (the iMessage app, whose board glides, shows them once it is at rest).
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            BoardGlow(
                tiles: game.outcome == nil ? game.position.checkers : [], color: BoardTheme.check,
                layout: layout, reducesMotion: reducesMotion)
            BoardTargets(
                tiles: showsLegalMoves ? interaction.targets : [],
                occupied: Set(game.placedPieces.map(\.cell)), layout: layout)
            BoardPieces(
                pieces: shownPieces, variant: game.variant, layout: layout,
                lifted: interaction.selected, lastMovedTo: game.lastMove?.move.to,
                turn: turn, drag: drag, reducesMotion: reducesMotion)
        }
        .contentShape(.rect)
        .gesture(dragGesture(layout))
        .rotationEffect(turn)
        .animation(reducesMotion ? nil : BoardTheme.turn, value: orientation)
    }

    private var reducesMotion: Bool { lowMotion || reduceMotion }

    /// Where the last move left and where it went.
    private var lastMoveTiles: [Cell] {
        guard showsLastMove, let move = game.lastMove?.move else { return [] }
        return [move.from, move.to]
    }

    /// A pawn waiting to be promoted is shown where it is going.
    private var shownPieces: [PlacedPiece] {
        guard let move = promotion.first else { return game.placedPieces }
        return game.placedPieces.compactMap { placed in
            if placed.cell == move.to { return nil }
            var shown = placed
            if placed.cell == move.from { shown.cell = move.to }
            return shown
        }
    }

    private var promotionPicker: some View {
        PromotionPicker(
            moves: promotion, side: game.sideToMove, variant: game.variant,
            choose: { move in
                promotion = []
                onMove(move)
            },
            cancel: { promotion = [] }
        )
        .transition(.opacity)
    }

    // MARK: - Touches

    private func dragGesture(_ layout: BoardLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, isTouching, _ in isTouching = true }
            .onChanged { touch in
                if !isPressed {
                    isPressed = true
                    press(layout.cell(at: touch.startLocation))
                }
                // A tap is never perfectly still.
                let moved = hypot(touch.translation.width, touch.translation.height) > 3
                if interaction.isHolding && (moved || drag.location != nil) {
                    drag.location = touch.location
                    meter?.moved()
                }
            }
            .onEnded { touch in
                isPressed = false
                release(layout.cell(at: touch.location))
            }
    }

    private func press(_ cell: Cell?) {
        interaction.press(cell, in: game, movable: promotion.isEmpty ? movable : [])
    }

    private func release(_ cell: Cell?) {
        let result = interaction.release(cell)
        drag.location = nil
        switch result {
        case .nothing: break
        case .move(let move): onMove(move)
        case .promotion(let moves): promotion = moves
        case .refused: refusals += 1
        }
    }

    /// A tap made without a finger, by VoiceOver or a keyboard.
    private func touch(_ cell: Cell) {
        press(cell)
        release(cell)
    }

    private func cancelTouch() {
        isPressed = false
        interaction.cancel()
        drag.location = nil
    }

    private func putDown() {
        interaction.putDown()
        promotion = []
        drag.location = nil
    }
}

extension View {
    /// Left to right in every language, for what a chess player reads one way only: the board
    /// and a game's score. A right-to-left language, Arabic or Hebrew, would otherwise mirror
    /// them: king and queen change sides, and each side's score lands beside the other. The
    /// rest of a game, its move list and buttons included, mirrors.
    public func neverMirrored() -> some View {
        environment(\.layoutDirection, .leftToRight)
    }
}
