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
    private let hint: BoardHint?
    private let passesIdleTouches: Bool
    private let speech: BoardSpeech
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
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiatesWithoutColor
    @Environment(\.dragMeter) private var meter
    @Environment(\.appTheme) private var theme

    /// - Parameters:
    ///   - orientation: The side at the bottom.
    ///   - movable: The sides whose pieces may be picked up, when it is their turn.
    ///   - showsLegalMoves: Whether to light up where a picked-up piece can go.
    ///   - showsLastMove: Whether the tile the last move left and the one it went to are tinted.
    ///   - showsCoordinates: Whether the edge tiles carry their file's letter and rank's number.
    ///   - lowMotion: As well as the system's own setting.
    ///   - hint: A piece to point the player to, which wiggles each time a new one comes.
    ///   - passesIdleTouches: Whether a touch that would do nothing, while nothing is picked up,
    ///     goes to what holds the board: on a page that scrolls, a swipe that starts on an empty
    ///     tile scrolls it (`touchArea`).
    ///   - speech: Which moves VoiceOver says as the board shows them.
    ///   - onPickUp: Called with the piece's tile, or nil when it is put down.
    ///   - onMove: Called with a legal move.
    public init(
        game: Game, orientation: Side = .white, movable: Set<Side> = [.white, .black],
        showsLegalMoves: Bool = true, showsLastMove: Bool = true, showsCoordinates: Bool = false,
        lowMotion: Bool = false, hint: BoardHint? = nil, passesIdleTouches: Bool = false,
        speech: BoardSpeech = .everyStep, onPickUp: @escaping (Cell?) -> Void = { _ in }, onMove: @escaping (Move) -> Void
    ) {
        self.game = game
        self.orientation = orientation
        self.movable = movable
        self.showsLegalMoves = showsLegalMoves
        self.showsLastMove = showsLastMove
        self.showsCoordinates = showsCoordinates
        self.lowMotion = lowMotion
        self.hint = hint
        self.passesIdleTouches = passesIdleTouches
        self.speech = speech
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

    /// From a checkmating move until its king has landed on its side and its tile is red: what
    /// says the game is over waits this long, so as not to cover it.
    public static let checkmateTime = Duration.seconds(
        BoardTheme.toppleWait + BoardTheme.toppleFlight + BoardTheme.mateTileFade)

    /// How far a board of `shape` drawn `width` wide reaches from its middle, upright, toward
    /// `angle` clockwise from straight up: to the farthest corner of a tile that way, from
    /// whichever side it is seen. What stands beside a turned board keeps clear of it so.
    public static func reach(of shape: BoardShape, width: CGFloat, toward angle: Angle) -> CGFloat {
        let layout = BoardLayout(shape, fitting: CGSize(width: width, height: .greatestFiniteMagnitude))
        let way = CGVector(dx: sin(angle.radians), dy: -cos(angle.radians))
        // Seen from Black's side, the board is turned half a circle.
        return max(layout.reach(toward: way), layout.reach(toward: CGVector(dx: -way.dx, dy: -way.dy)))
    }

    public var body: some View {
        GeometryReader { space in
            let layout = BoardLayout(game.board, fitting: space.size)
            ZStack {
                Group {
                    turnedBoard(layout)
                    BoardAccessibility(
                        game: game, layout: layout, orientation: orientation, movable: movable,
                        interaction: interaction, showsLegalMoves: showsLegalMoves, showsLastMove: showsLastMove,
                        touch: touch, putDown: putDown)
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
        .onChange(of: interaction.selected) {
            onPickUp(interaction.selected)
            sayLegalMoves()
        }
        .onChange(of: game.moves) { old, new in sayLastMove(isBack: new.count < old.count) }
        .onChange(of: isTouching) {
            frameRate.set(active: isTouching)
            if !isTouching && isPressed { cancelTouch() }
        }
        .onDisappear { frameRate.set(active: false) }
        .sensoryFeedback(.error, trigger: refusals)
        // A wiggle VoiceOver cannot see: it says the piece's tile instead.
        .onChange(of: hint) {
            guard let hint else { return }
            Speech.say(BoardAccessibility.label(for: hint.cell, in: game))
        }
    }

    // MARK: - Drawing

    private func turnedBoard(_ layout: BoardLayout) -> some View {
        let turn = orientation == .white ? Angle.zero : .degrees(180)
        return ZStack {
            BoardTiles(board: game.board, layout: layout)
            BoardTint(tiles: lastMoveTiles, color: theme.lastMove, layout: layout)
            if differentiatesWithoutColor { outlines(layout) }
            BoardMateTile(tile: matedKing, layout: layout, reducesMotion: reducesMotion)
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
                occupied: Set(game.placedPieces.map(\.cell)), promotions: interaction.promotions,
                turn: turn, layout: layout)
            BoardPieces(
                pieces: shownPieces, variant: game.variant, layout: layout,
                lifted: interaction.selected, takeable: takeable, lastMovedTo: game.lastMove?.move.to,
                hint: hint, toppled: matedKing, turn: turn, drag: drag, reducesMotion: reducesMotion)
        }
        .contentShape(touchArea(layout))
        .gesture(dragGesture(layout))
        .rotationEffect(turn)
        .animation(reducesMotion ? nil : BoardTheme.turn, value: orientation)
    }

    /// With Differentiate Without Color, a line round what is otherwise told by colour alone: thin
    /// round the last move's tiles, thick and broken round each piece that may be taken.
    private func outlines(_ layout: BoardLayout) -> some View {
        ZStack {
            BoardOutline(tiles: lastMoveTiles, layout: layout)
            BoardOutline(tiles: Array(takeable), layout: layout, isBroken: true)
        }
    }

    private var reducesMotion: Bool { lowMotion || reduceMotion }

    /// Where the board takes a touch: all of it, or, passing idle touches, only the tiles of the
    /// pieces that may be picked up until one is. A touch anywhere else then would do nothing here
    /// (`BoardInteraction.press`). Once a finger is down or a piece is up, all of it again.
    private func touchArea(_ layout: BoardLayout) -> ScaledToFrame {
        guard passesIdleTouches, interaction.selected == nil, !isPressed else {
            return ScaledToFrame(path: Path(CGRect(origin: .zero, size: layout.size)), size: layout.size)
        }
        let side = game.sideToMove
        let pieces = game.outcome == nil && promotion.isEmpty && movable.contains(side)
            ? game.position.pieces(of: side).map(\.cell) : []
        return ScaledToFrame(path: Path(tiles: pieces, in: layout), size: layout.size)
    }

    /// The pieces the piece picked up may take, which glow red where an empty tile has a dot.
    private var takeable: Set<Cell> {
        guard showsLegalMoves else { return [] }
        return Set(interaction.targets.filter { game.position[$0] != nil })
    }

    /// Where the last move left and where it went.
    private var lastMoveTiles: [Cell] {
        guard showsLastMove, let move = game.lastMove?.move else { return [] }
        return [move.from, move.to]
    }

    /// The king checkmated, which lies toppled on a red tile, whichever side it is.
    private var matedKing: Cell? {
        guard case .checkmate(let winner) = game.outcome else { return nil }
        return game.position.royalCell(of: winner.opponent)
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
        case .refused:
            refusals += 1
            // The buzz alone does not say what it is about.
            Speech.say(packageString("Can't move there"))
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

// MARK: - VoiceOver

extension BoardView {
    /// The move just played, or, once the player has stepped back or taken a move back, the one the
    /// board now stands after. One made by a side that nobody here plays comes unasked for, and is
    /// said to the end, as is one that ends the game.
    private func sayLastMove(isBack: Bool) {
        guard speech == .everyStep || speech == .playedMoves && !isBack else { return }
        let isAnswer = game.lastMove.map {
            !movable.contains($0.piece.side) && movable.contains(game.sideToMove)
        } ?? false
        Speech.say(
            game.spokenLastMove ?? packageString("First move"),
            isAnswer || game.outcome != nil ? .urgent : .normal)
    }

    /// "Legal moves, 6", as a piece is picked up: where a sighted player sees the dots.
    private func sayLegalMoves() {
        guard showsLegalMoves, interaction.selected != nil else { return }
        Speech.say("\(packageString("Legal moves")), \(interaction.targets.count)", .queued)
    }
}

/// Which moves VoiceOver says as a board shows them (`BoardView`).
public enum BoardSpeech: Sendable {
    /// None: a picture of a game.
    case nothing
    /// Each as it is played, but nothing as one is taken back, which something else speaks of.
    case playedMoves
    /// Each as it is played, and, stepping through a game or taking a move back, the move the board
    /// then stands after.
    case everyStep
}

/// A piece the player is pointed to, as a puzzle's hint points to the piece to move. It is not
/// tinted: it rocks on its base, twice, each time a hint comes, and VoiceOver says its tile.
public struct BoardHint: Equatable, Sendable {
    public let cell: Cell
    /// Goes up with each hint, so that the same piece pointed to again wiggles again.
    public let count: Int

    public init(cell: Cell, count: Int) {
        self.cell = cell
        self.count = count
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
