import Foundation
import HexChessCore

/// An online game as the Lock Screen and the Dynamic Island show it: the whole board, whose turn it
/// is, the last move and how the game ended. The app sends a new one after every move, and the Live
/// Activity draws it (`LiveGameBanner`). ActivityKit takes at most 4 KB of it.
public struct LiveGame: Codable, Hashable, Sendable {
    /// How a game that is over ended for the player on this device.
    public enum Result: String, Codable, Sendable {
        case won, lost, drawn
    }

    /// The variant's id.
    public var variant: String
    public var opponentName: String
    /// The side played on this device.
    public var playsWhite: Bool
    public var whiteToMove: Bool
    /// Every tile, in order: a piece's letter, upper case for White and lower case for Black, or
    /// "." for an empty tile.
    public var board: String
    /// The last move's two tiles, from and to. Empty before the first move.
    public var lastMove: [Int]
    /// What the last move captured: its letter, cased as on `board`.
    public var captured: String?
    /// The tile of a king in check, or checkmated.
    public var check: Int?
    /// Nil while the game goes on.
    public var result: Result?
    /// How the game ended, as `Outcome.methodName` names it.
    public var ending: String?
    public var lastUpdated: Date

    /// `game` as `side` sees it, playing `opponentName`.
    public init(_ game: Game, playedAs side: Side, against opponentName: String, at date: Date = .now) {
        let rules = game.variant
        let position = game.position
        variant = rules.id.rawValue
        self.opponentName = opponentName
        playsWhite = side == .white
        whiteToMove = position.sideToMove == .white
        board = String(game.board.allCells.map { cell in
            position[cell].map { Self.letter(for: $0, in: rules) } ?? Self.emptyTile
        })
        lastMove = game.lastMove.map { [$0.move.from.index, $0.move.to.index] } ?? []
        captured = game.lastMove?.captured.map { String(Self.letter(for: $0, in: rules)) }
        check = position.isInCheck ? position.royalCell(of: position.sideToMove)?.index : nil
        if let outcome = game.outcome {
            result = rules.winner(of: outcome).map { $0 == side ? .won : .lost } ?? .drawn
            ending = outcome.methodName
        }
        lastUpdated = date
    }
}

// MARK: - The board

extension LiveGame {
    static let emptyTile: Character = "."

    static func letter(for piece: Piece, in variant: Variant) -> Character {
        let letter = variant.kind(withID: piece.kind)?.letter ?? "?"
        return piece.side == .white ? letter : Character(letter.lowercased())
    }

    static func piece(lettered letter: Character, in variant: Variant) -> Piece? {
        guard letter != emptyTile,
              let kind = variant.pieces.first(where: { $0.letter == Character(letter.uppercased()) })
        else { return nil }
        return Piece(letter.isUppercase ? .white : .black, kind.id)
    }

    /// Nil for a variant this build does not know, which only a newer app could have sent.
    var rules: Variant? { Variant.withID(Variant.ID(rawValue: variant)) }

    /// The side played on this device.
    var side: Side { playsWhite ? .white : .black }

    /// Every piece and its tile.
    func pieces(in variant: Variant) -> [(cell: Cell, piece: Piece)] {
        board.enumerated().compactMap { index, letter in
            guard index < variant.board.cellCount,
                  let piece = Self.piece(lettered: letter, in: variant) else { return nil }
            return (Cell(index: index), piece)
        }
    }

    /// The piece the last move left on its tile: the one that moved, or what a pawn became.
    func movedPiece(in variant: Variant) -> Piece? {
        guard lastMove.count == 2 else { return nil }
        return pieces(in: variant).first { $0.cell.index == lastMove[1] }?.piece
    }
}

// MARK: - What it says

extension LiveGame {
    /// The game goes on, and the next move is this player's.
    public var isYourMove: Bool { result == nil && whiteToMove == playsWhite }

    /// The game goes on, and the next move is the opponent's: their name is in the headline.
    public var isOpponentsMove: Bool { result == nil && whiteToMove != playsWhite }

    /// The side to move is in check, and the game goes on.
    public var isCheck: Bool { result == nil && check != nil }

    /// "Your turn!", "Waiting on Sam…", "You won!", "You lost", or "Draw by Threefold
    /// Repetition!": a draw says in this line how it came about.
    public var headline: String {
        switch result {
        case .won: packageString("You won!")
        case .lost: packageString("You lost")
        case .drawn: String(format: packageString("Draw by %@!"), packageString(ending ?? ""))
        case nil: isYourMove
            ? packageString("Your turn!") : String(format: packageString("Waiting on %@…"), opponentName)
        }
    }

    /// After a win or a loss, how it came about, "Checkmate" or "Stalemate": VoiceOver says it, and
    /// the headline's colour shows the rest.
    public var endingLine: String? {
        result == .drawn ? nil : ending.map(packageString)
    }

    /// "Rook to i5", or "Bishop took pawn on k7", after the piece's picture; before the first
    /// move, whose it is. Who moved goes without saying: whoever is not to move now. A capture is
    /// told in the past, as done: under "Waiting on Sam…" a present "takes" read as still to come.
    public var moveLine: String? {
        if lastMove.isEmpty, result == nil {
            return isYourMove ? packageString("Make the first move!") : packageString("Your opponent moves first")
        }
        guard lastMove.count == 2, let rules, lastMove[1] < rules.board.cellCount,
              let mover = movedPiece(in: rules).flatMap({ rules.kind(withID: $0.kind) }) else { return nil }
        let taken = captured?.first.flatMap { Self.piece(lettered: $0, in: rules) }
            .flatMap { rules.kind(withID: $0.kind) }
        return Self.moveWords(mover, taking: taken, to: rules.board.name(of: Cell(index: lastMove[1])))
    }

    /// "Rook to i5", or "Bishop took pawn on k7": the words of `moveLine` and of a game's
    /// `lastMoveLine`, with Korean's particles those the names take (`KoreanParticles`).
    static func moveWords(_ mover: PieceKind, taking taken: PieceKind?, to tile: String) -> String {
        let words = if let taken {
            String(format: packageString("%@ took %@ on %@"), mover.localizedName, nameInASentence(taken), tile)
        } else {
            String(format: packageString("%@ to %@"), mover.localizedName, tile)
        }
        return KoreanParticles.resolved(words)
    }

    /// A piece's name inside a sentence. The names are capitalised as titles, as the promotion
    /// picker shows them; English writes them in lower case in a sentence ("the rook"). Other
    /// languages keep them as their translators wrote them, German's nouns for one.
    static func nameInASentence(_ kind: PieceKind) -> String {
        let name = kind.localizedName
        return Bundle.module.preferredLocalizations.first == "en" ? name.lowercased() : name
    }

    /// For the Dynamic Island's narrow corner: nil while waiting, which an hourglass shows.
    public var shortStatus: String? {
        switch result {
        case .won: packageString("You won!")
        case .lost: packageString("You lost")
        case .drawn: "½–½"
        case nil: isYourMove ? packageString("Your turn!") : nil
        }
    }

    /// Said by VoiceOver for the whole Live Activity.
    public var spokenSummary: String {
        let check = isCheck ? packageString("Check!") : nil
        return [isOpponentsMove ? nil : opponentName, headline, endingLine, moveLine, check]
            .compactMap { $0 }
            .joined(separator: ". ")
    }
}
