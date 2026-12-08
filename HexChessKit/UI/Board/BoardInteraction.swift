import HexChessCore

/// What the player is doing with a piece: which is picked up, and what letting go would mean.
///
/// Two ways to move, freely mixed: drag a piece to a tile, or tap the piece and then the tile.
struct BoardInteraction: Equatable {
    /// What letting go did.
    enum Release: Equatable {
        case nothing
        case move(Move)
        /// The same move with each piece the pawn may become.
        case promotion([Move])
        /// Not a legal move.
        case refused
    }

    private(set) var selected: Cell?
    private(set) var legalMoves: [Move] = []
    /// The touch began on the selected piece, so moving the finger moves it.
    private(set) var isHolding = false
    /// The piece was already selected when touched, so a tap puts it down.
    private var tapPutsDown = false

    var targets: [Cell] {
        var seen: Set<Cell> = []
        return legalMoves.map(\.to).filter { seen.insert($0).inserted }
    }

    /// The targets on which the pawn picked up would be promoted.
    var promotions: Set<Cell> {
        Set(legalMoves.filter { $0.promotion != nil }.map(\.to))
    }

    mutating func press(_ cell: Cell?, in game: Game, movable: Set<Side>) {
        guard let cell else { return putDown() }

        if cell == selected {
            isHolding = true
            tapPutsDown = true
        } else if game.outcome == nil, movable.contains(game.sideToMove),
                  game.position[cell]?.side == game.sideToMove {
            selected = cell
            legalMoves = game.position.legalMoves(from: cell)
            isHolding = true
            tapPutsDown = false
        }
    }

    mutating func release(_ cell: Cell?) -> Release {
        guard let selected else { return .nothing }
        isHolding = false

        if cell == selected {
            if tapPutsDown { putDown() }
            return .nothing
        }
        let moves = legalMoves.filter { $0.to == cell }
        putDown()
        return switch moves.count {
        case 0: .refused
        case 1: .move(moves[0])
        default: .promotion(moves)
        }
    }

    /// The touch was taken away, by a system gesture for example.
    mutating func cancel() { putDown() }

    mutating func putDown() { self = BoardInteraction() }
}
