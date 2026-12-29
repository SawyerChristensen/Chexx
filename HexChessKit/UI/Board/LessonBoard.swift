import HexChessCore
import SwiftUI

/// A board with a piece alone on it, for learning how it moves: every tile it may go to is lit
/// yellow, all the time, as the 1.x rules' pictures lit them. The piece is picked up as a game's is
/// (Sawyer, December 2026): a touch lifts it, trembling, with the dots a game shows over the tiles
/// it may go to, and a star where a pawn would be promoted (`BoardTargets`); a second tap puts it
/// down. Picked up, a tap on one of its tiles sends it there, as does dragging it onto one, and a
/// tap on any other tile puts it down. A tap on a lit tile sends the piece that may go there
/// whether or not it was picked up. The yellow fades as the piece sets off, and the tiles it may go
/// to from where it lands fade in once it is there. Nothing marks where it came from: there is no
/// last move here, only a piece and its moves.
///
/// The pawn's board has two (`Lesson`): one to step up its file, and one a step from the end of its
/// file. A pawn that reaches the end asks what it becomes, as a game's does (`PromotionPicker`), and
/// is that piece from then on, going nowhere more and never picked up; a touch outside the question
/// takes the step back. The board starts again only when it is made again: the Learn tab makes it
/// again once its page has left the screen.
///
/// The tiles are the player's theme's (`appTheme`), as a game's are; the yellow is the same in
/// every theme. Unlike `BoardView` it holds its own state: the lesson is the board's alone.
public struct LessonBoard: View {
    @State private var lesson: Lesson
    /// The tiles lit: where the pieces may go from where they stand, or, while one moves, from
    /// where it set off.
    @State private var lit: [Cell]
    @State private var isLit = true
    /// From the tap or drop that sends a piece until the tiles are lit again; touches are ignored.
    @State private var isMoving = false
    /// The piece picked up (`Lesson.Man.id`), lifted and trembling, with dots where it may go.
    @State private var selected: Cell?
    /// It was already picked up when the finger came down, so lifting the finger where it stands
    /// puts it down.
    @State private var tapPutsDown = false
    /// The piece under a finger (`Lesson.Man.id`).
    @State private var held: Cell?
    /// Where the finger has taken it, once it has moved.
    @State private var dragLocation: CGPoint?
    /// A pawn's step onto the end of its file, a move for each piece it may become. It is shown
    /// there until the question is answered.
    @State private var promotion: [Move] = []
    /// What the pawn becomes is being asked.
    @State private var isAsking = false
    /// Goes up each time a piece is let go of where it may not go: the phone buzzes, as in a game.
    @State private var refusals = 0
    /// A finger is on a piece. Cleared after the touch's end has been handled, unless the system
    /// took the touch away (a page scrolling, say), which then puts the piece down.
    @GestureState private var isTouching = false
    /// Holds the screen at 120 while a finger is on a piece, as a game's board does: a drag is no
    /// animation, so nothing else asks, and on an iPhone 17 a piece carried across a lesson's
    /// board was drawn at 60 (Instruments, December 2026).
    @State private var frameRate = FrameRateRequest()

    @ReducesMotion private var reducesMotion: Bool

    /// The coordinates a drag is measured in: the board's own.
    private static let space = "lessonBoard"
    /// Over the tiles a piece may go to: bright, so that there is no missing them.
    static let litColor = Color(red: 1, green: 0.96, blue: 0.62)

    private static let glide = Animation.easeInOut(duration: 0.4)
    private static let fadeOut = Animation.easeOut(duration: 0.15)
    private static let fadeIn = Animation.easeIn(duration: 0.3)

    /// - Parameter kind: The piece, White's, in the middle of the board; pawns, on the tile one
    ///   starts a game on nearest the middle, so that it may step two, and a step from the end of a
    ///   file, to be promoted.
    public init(_ kind: PieceKind.ID, in variant: Variant = .glinski) {
        let lesson = Lesson(kind, in: variant)
        _lesson = State(initialValue: lesson)
        _lit = State(initialValue: lesson.targets)
    }

    public var body: some View {
        let board = lesson.variant.board
        GeometryReader { space in
            let layout = BoardLayout(board, fitting: space.size)
            ZStack {
                ZStack {
                    BoardTiles(board: board, layout: layout)
                    BoardTint(tiles: lit, color: Self.litColor, layout: layout)
                        .opacity(isLit ? 1 : 0)
                    dots(layout)
                    // Only the lit tiles take a tap, or, while a piece is picked up, every tile: a
                    // tap anywhere else is left to what holds the board, which may turn the page.
                    Color.clear
                        .contentShape(ScaledToFrame(path: Path(tiles: touchable, in: layout), size: layout.size))
                        .onTapGesture(coordinateSpace: .named(Self.space)) { location in
                            if let cell = layout.cell(at: location) { tap(cell) }
                        }
                    ForEach(shownMen) { man in
                        piece(man, layout)
                    }
                    // A promoted piece is never picked up: a touch on it is a touch on its tile.
                    ForEach(shownMen.filter { !$0.isPromoted }) { man in
                        handle(man, layout)
                    }
                    accessibility(layout)
                }
                .coordinateSpace(.named(Self.space))
                .neverMirrored()
                // Its words go the language's way.
                if isAsking {
                    PromotionPicker(
                        moves: promotion, side: .white, variant: lesson.variant,
                        choose: promote, cancel: takeBack)
                    .transition(.opacity)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .position(x: space.size.width / 2, y: space.size.height / 2)
        }
        .aspectRatio(BoardLayout.aspectRatio(of: board), contentMode: .fit)
        .sensoryFeedback(.error, trigger: refusals)
        .onChange(of: isTouching) {
            frameRate.set(active: isTouching)
            if !isTouching && held != nil { putDown(animated: false) }
        }
        .onDisappear {
            frameRate.set(active: false)
            putDown(animated: false)
        }
    }

    /// The pieces where they are shown: a pawn being promoted on the tile it is going to.
    private var shownMen: [Lesson.Man] {
        guard let move = promotion.first else { return lesson.men }
        return lesson.men.map { man in
            var shown = man
            if man.cell == move.from { shown.cell = move.to }
            return shown
        }
    }

    /// The tiles that take a tap.
    private var touchable: [Cell] {
        if selected != nil { return lesson.variant.board.allCells }
        return isLit ? lit : []
    }

    /// The piece picked up.
    private var picked: Lesson.Man? {
        lesson.men.first { $0.id == selected }
    }

    /// Where the piece picked up may go, as a game marks it. Never animated: they come with the
    /// piece's lifting and go with its setting off, as a game's do.
    private func dots(_ layout: BoardLayout) -> some View {
        BoardTargets(
            tiles: picked.map(lesson.targets(of:)) ?? [],
            occupied: Set(lesson.men.map(\.cell)),
            promotions: picked.map(lesson.promotions(of:)) ?? [],
            turn: .zero, layout: layout)
    }

    // MARK: - The pieces

    /// The piece as drawn. It takes no touches: its `handle` does, which stays where the piece
    /// stands however far a finger carries it.
    private func piece(_ man: Lesson.Man, _ layout: BoardLayout) -> some View {
        let size = layout.radius * BoardTheme.pieceScale
        let home = layout.center(of: man.cell)
        let isLifted = selected == man.id
        let drop = reducesMotion ? nil : BoardTheme.drop
        return PieceImage(piece: man.piece, variant: lesson.variant)
            .frame(width: size, height: size)
            .modifier(Wobble(isOn: isLifted && !reducesMotion))
            .scaleEffect(isLifted ? BoardTheme.liftedScale : 1)
            .animation(drop, value: isLifted)
            .position(held == man.id ? dragLocation ?? home : home)
            .zIndex(isLifted ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Where a piece takes a touch: over it where it stands, and never changing while a finger
    /// is on it, wherever the finger takes the piece.
    private func handle(_ man: Lesson.Man, _ layout: BoardLayout) -> some View {
        let size = layout.radius * BoardTheme.pieceScale
        return Color.clear
            .frame(width: size, height: size)
            .contentShape(.rect)
            .gesture(drag(man, layout))
            .position(layout.center(of: man.cell))
            .accessibilityHidden(true)
    }

    /// As a game's piece: picked up as the finger comes down, carried once it moves, and on
    /// letting go sent where it was carried, put back if it may not go there, or, not carried,
    /// left picked up, or put down if it already was.
    private func drag(_ man: Lesson.Man, _ layout: BoardLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .updating($isTouching) { _, isTouching, _ in isTouching = true }
            .onChanged { touch in
                if held == nil {
                    guard !isMoving else { return }
                    held = man.id
                    tapPutsDown = selected == man.id
                    selected = man.id
                }
                guard held == man.id else { return }
                // A tap is never perfectly still.
                if dragLocation != nil || hypot(touch.translation.width, touch.translation.height) > 3 {
                    dragLocation = touch.location
                }
            }
            .onEnded { touch in
                guard held == man.id else { return }
                let cell = layout.cell(at: touch.location)
                guard dragLocation != nil, cell != man.cell else {
                    // A tap, or carried back to where it stands.
                    withAnimation(reducesMotion ? nil : BoardTheme.drop) {
                        held = nil
                        dragLocation = nil
                        if tapPutsDown { selected = nil }
                    }
                    return
                }
                let moves = cell.map { cell in lesson.moves(of: man).filter { $0.to == cell } } ?? []
                if !moves.isEmpty, send(moves) { return }
                refuse()
            }
    }

    /// A tap on a tile, not on a piece: one the piece picked up may go to sends it there, as does
    /// any lit tile the piece that may go there; any other puts the piece down. The edge of a
    /// piece's own tile, past the piece, is the piece.
    private func tap(_ cell: Cell) {
        if let man = lesson.men.first(where: { $0.cell == cell }), !man.isPromoted {
            if selected == man.id { putDown(animated: true) } else { selected = man.id }
            return
        }
        let moves = picked.map { lesson.moves(of: $0).filter { $0.to == cell } } ?? []
        if send(moves.isEmpty ? lesson.moves(to: cell) : moves) { return }
        if selected != nil { refuse() }
    }

    /// Let go where it may not go: put down, with a buzz.
    private func refuse() {
        refusals += 1
        Speech.say(packageString("Can't move there"))
        putDown(animated: true)
    }

    private func putDown(animated: Bool) {
        withAnimation(animated && !reducesMotion ? BoardTheme.drop : nil) {
            held = nil
            dragLocation = nil
            selected = nil
        }
    }

    // MARK: - Moving

    /// Sends a piece where `moves` go, if it may go there, and says whether it did: the yellow
    /// fades as it sets off, and the tiles are lit again once it has landed. A pawn onto the end
    /// of its file first asks what it becomes.
    @discardableResult
    private func send(_ moves: [Move]) -> Bool {
        guard let move = moves.first, !isMoving, isLit, lit.contains(move.to) else { return false }
        isMoving = true
        if move.promotion == nil { say(move) }
        // The dots go at once, as a game's do.
        selected = nil
        let promotes = move.promotion != nil
        let go = {
            if promotes { promotion = moves } else { lesson.play(move) }
            held = nil
            dragLocation = nil
        }
        guard !reducesMotion else {
            isLit = false
            go()
            promotes ? ask() : light()
            return true
        }
        withAnimation(Self.fadeOut) { isLit = false }
        withAnimation(Self.glide) {
            go()
        } completion: {
            promotes ? ask() : light()
        }
        return true
    }

    private func ask() {
        withAnimation(reducesMotion ? nil : Self.fadeIn) { isAsking = true }
    }

    /// The pawn becomes the piece chosen, where it stands.
    private func promote(_ move: Move) {
        withAnimation(reducesMotion ? nil : Self.fadeOut) { isAsking = false }
        promotion = []
        say(move)
        lesson.play(move)
        light()
    }

    /// Asked what it becomes, the player looked away: the pawn goes back.
    private func takeBack() {
        withAnimation(reducesMotion ? nil : Self.fadeOut) { isAsking = false }
        guard !reducesMotion else {
            promotion = []
            return light()
        }
        withAnimation(Self.glide) {
            promotion = []
        } completion: {
            light()
        }
    }

    /// Lights the tiles the pieces may go to from where they stand.
    private func light() {
        isLit = false
        lit = lesson.targets
        withAnimation(reducesMotion ? nil : Self.fadeIn) { isLit = true }
        isMoving = false
    }

    // MARK: - VoiceOver

    /// The pieces, and a button on each lit tile that sends one there: for VoiceOver and for UI
    /// tests to find, as `BoardAccessibility` is a game's. Touches go through to the board.
    private func accessibility(_ layout: BoardLayout) -> some View {
        let board = lesson.variant.board
        let size = layout.radius * 1.5
        let order = board.readingOrder(seenFrom: .white)
        return ZStack {
            ForEach(shownMen) { man in
                Color.clear
                    .frame(width: size, height: size)
                    .accessibilityElement()
                    .accessibilityLabel(label(of: man))
                    // Picked up, as a game's tile says it.
                    .accessibilityAddTraits(selected == man.id ? .isSelected : [])
                    .accessibilityIdentifier(A11y.Board.tile(board.name(of: man.cell)))
                    .position(layout.center(of: man.cell))
            }
            ForEach(isLit ? order.filter(lit.contains) : [], id: \.self) { cell in
                Color.clear
                    .frame(width: size, height: size)
                    .accessibilityElement()
                    .accessibilityLabel(board.name(of: cell))
                    .accessibilityValue(packageString("Can move here"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(A11y.Board.tile(board.name(of: cell)))
                    .accessibilityAction { send(lesson.moves(to: cell)) }
                    .position(layout.center(of: cell))
            }
        }
        .allowsHitTesting(false)
    }

    /// "Rook to f9", or "Pawn to d9, Queen": what a tap on a lit tile did.
    private func say(_ move: Move) {
        guard let piece = lesson.men.first(where: { $0.cell == move.from })?.piece,
              let kind = lesson.variant.kind(withID: piece.kind) else { return }
        let words = LiveGame.moveWords(kind, taking: nil, to: lesson.variant.board.name(of: move.to))
        let became = move.promotion.flatMap { lesson.variant.kind(withID: $0) }?.localizedName
        Speech.say([words, became].compactMap { $0 }.joined(separator: ", "))
    }

    /// For example "f6, White, Rook", as a game's board says it.
    private func label(of man: Lesson.Man) -> String {
        let kind = lesson.variant.kind(withID: man.piece.kind)?.localizedName ?? ""
        return [lesson.variant.board.name(of: man.cell), man.piece.side.localizedName, kind]
            .joined(separator: ", ")
    }
}
