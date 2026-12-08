import Foundation
import HexChessCore

/// A finished game as a link carries it, for whoever opens the link to step through:
///
///     https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&bi=…&m=3Nv9Tw…&e=rb
///
/// The game-over card's Share sends one (`GameShare`, in the app). The link is the game: no server
/// keeps it. It is after the `?`, where the studio's site reads it, so that the link's preview in
/// a message is a picture of that game's board (`Backend/cloudflare/src/share`, which plays the
/// moves again and draws it, and keeps nothing). So the moves and the names do reach the site,
/// whenever a preview is made or the page is opened (Sawyer, December 2026: one link with its
/// board, in place of a picture, a line and a link).
///
/// After the `?`, items joined by `&`, an item the reader does not know passed over:
///
/// - `g`: the variant's id.
/// - `w`, `b`: the players' names as the game ended, each left out for a seat known only by its
///   colour. `wi`, `bi`: their ids on the Hex Chess server, by which the app asks for their name
///   and picture as they are now (`GameReplay`, in the app).
/// - `m`: the moves (`SharedMoves`), three characters each in Gliński's game. Left out for none.
/// - `e`: how the players ended it, where the board did not: `rw` White resigned, `rb` Black did,
///   `d` a draw agreed. Last, so that a link cut short is of a game not over, and is refused.
///
/// So a link is some 40 characters and three for every move: 400 for a game of 60 moves a side,
/// 1,000 for one of 160, and each player's name and id (28 characters) besides. It ends in a
/// letter or a digit, which no message app takes for punctuation after it.
///
/// Anyone can write a link, so reading one trusts nothing: a link that is not whole is refused,
/// never trapped on, and the moves are played as 1.x's are, on trust (`Game.init(_:trusting:)`),
/// since a game begun on 1.x may hold a move 2.0 would not make. A link proves nothing about who
/// played: it is a game to look at. The server reads a link as this does (`link.ts` there, and
/// its tests): change one only with the other.
public struct SharedGame: Hashable, Sendable {
    /// Who sat at one side.
    public struct Player: Hashable, Sendable {
        /// Their name as the game ended; nil for a seat known only by its colour.
        public let name: String?
        /// Their id on the Hex Chess server; nil for the CPU, and for anyone the game did not
        /// know by one.
        public let id: String?

        /// A name is kept to one line, trimmed, and to `longestName` characters; an id that is not
        /// one of the server's (`isPlayerID` there: letters and digits) is dropped, since it is
        /// put in an address.
        public init(name: String? = nil, id: String? = nil) {
            self.name = name.flatMap(Self.cleaned)
            self.id = id.flatMap { id in
                (1...128).contains(id.utf8.count) && id.utf8.allSatisfy(SharedMoves.isDigit) ? id : nil
            }
        }

        public static let longestName = 40

        private static func cleaned(_ name: String) -> String? {
            // A line break, a tab or anything else unprintable is a space.
            let printable = name.unicodeScalars.map {
                CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) ? " " : $0
            }
            let trimmed = String(String.UnicodeScalarView(printable)).trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : String(trimmed.prefix(longestName))
        }
    }

    public var variant: Variant.ID
    public var moves: [Move]
    /// How the players ended it, a resignation or a draw agreed; nil where the board did, which
    /// the moves say.
    public var ending: Outcome?
    public var white: Player
    public var black: Player

    public init(
        variant: Variant.ID, moves: [Move], ending: Outcome? = nil, white: Player = Player(),
        black: Player = Player()
    ) {
        self.variant = variant
        self.moves = moves
        self.ending = ending
        self.white = white
        self.black = black
    }

    /// `game` as its link carries it. Nil while the game goes on: only a finished one is shared.
    public init?(_ game: Game, white: Player = Player(), black: Player = Player()) {
        guard let outcome = game.outcome else { return nil }
        self.init(
            variant: game.variant.id, moves: game.moves, ending: outcome.isOnTheBoard ? nil : outcome,
            white: white, black: black)
    }

    public subscript(side: Side) -> Player { side == .white ? white : black }

    /// More moves than any game has: a link with more is refused before it is played.
    public static let longestGame = 1000

    /// The game, played again from its moves and ended as its players ended it. Throws for a
    /// variant this version does not know, a move from an empty tile or the wrong side's piece,
    /// and a game that is not over.
    public func game() throws(FormatError) -> Game {
        let variant = try checked()
        let played: Game
        do {
            played = try Game(variant, trusting: moves)
        } catch {
            throw .unreadableMove(MoveText.text(for: error.move, in: variant))
        }
        guard let ending else {
            guard played.outcome != nil else { throw .unfinishedGame }
            return played
        }
        // Only its players end a game so, and only one the board has not ended.
        guard let ended = played.ended(ending) else { throw .notASharedGame }
        return ended.game
    }

    /// The variant, once every move is seen to be on its board and to promote to one of its pieces.
    private func checked() throws(FormatError) -> Variant {
        guard let variant = Variant.withID(variant) else { throw .unknownVariant(variant.rawValue) }
        guard moves.count <= Self.longestGame else { throw .notASharedGame }
        for move in moves {
            let isOnBoard = move.from.index < variant.board.cellCount && move.to.index < variant.board.cellCount
            let isPromotionKnown = move.promotion.map { variant.kind(withID: $0) != nil } ?? true
            guard isOnBoard, isPromotionKnown else { throw .unreadableMove("\(move.from.index) \(move.to.index)") }
        }
        return variant
    }
}

// MARK: - Links

extension SharedGame {
    /// Where the links lead: Hex Chess's part of the studio's site, beside the invites' (`GameLink`,
    /// in the app).
    public static let home = URL(string: "https://owlorchard.com/hexchess/game")!

    public func url() throws(FormatError) -> URL {
        let variant = try checked()
        var items = [("g", self.variant.rawValue)]
        for (key, player) in [("w", white), ("b", black)] {
            if let name = player.name { items.append((key, name)) }
            if let id = player.id { items.append((key + "i", id)) }
        }
        if !moves.isEmpty { items.append(("m", SharedMoves(variant).text(for: moves))) }
        switch ending {
        case .resignation(let winner): items.append(("e", winner == .white ? "rb" : "rw"))
        case .agreement: items.append(("e", "d"))
        default: break
        }
        let query = items.map { "\($0)=\(Self.escaped($1))" }.joined(separator: "&")
        guard let url = URL(string: Self.home.absoluteString + "?" + query) else { throw .notASharedGame }
        return url
    }

    /// Throws `notASharedGame` for any other address, and for a link that is not whole.
    public init(url: URL) throws(FormatError) {
        guard url.scheme?.lowercased() == "https", url.host()?.lowercased() == Self.home.host(),
              url.pathComponents == Self.home.pathComponents,
              let query = url.query(percentEncoded: true)
        else { throw .notASharedGame }

        var items: [Substring: String] = [:]
        for item in query.split(separator: "&") {
            let parts = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let value = parts[1].removingPercentEncoding else { continue }
            items[parts[0]] = value
        }

        guard let id = items["g"] else { throw .notASharedGame }
        guard let variant = Variant.withID(Variant.ID(rawValue: id)) else { throw .unknownVariant(id) }
        self.variant = variant.id
        moves = try SharedMoves(variant).moves(from: items["m"] ?? "")
        guard moves.count <= Self.longestGame else { throw .notASharedGame }
        ending = switch items["e"] {
        case nil: nil
        case "rw": .resignation(winner: .black)
        case "rb": .resignation(winner: .white)
        case "d": .agreement
        default: throw .notASharedGame
        }
        white = Player(name: items["w"], id: items["wi"])
        black = Player(name: items["b"], id: items["bi"])
    }

    /// Everything but letters, digits and `-._~` as `%` and two digits, so that no message app
    /// ends the link early at a space or a bracket in a name, and no server reads a `+` as a space.
    private static func escaped(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    private static let unreserved = CharacterSet(
        charactersIn: "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._~")
}

// MARK: - Moves

/// A game's moves as a link carries them: each a number, written with the digits 0-9, A-Z and a-z,
/// as many of them as the variant's largest number needs: three in Gliński's game. The number is
/// `(from × tiles + to) × (pieces + 1) + promotion`: the tiles by their index on the variant's
/// board, the promotion 0 for none or else the piece's place among the variant's, counted from 1.
///
/// Every tile and any promotion exactly, whichever moves are legal, so that fixing a rule cannot
/// change what an old link says. It does hold a variant to its board's tiles and its pieces' order
/// for good, as `Variant.id` is for good: `SharedGameTests` has a link written out to say so.
struct SharedMoves {
    private let cells: Int
    private let kinds: [PieceKind.ID]
    /// One more than the largest number a move can be.
    private let limit: Int
    /// How many digits a move takes.
    let width: Int

    private static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".utf8)

    init(_ variant: Variant) {
        cells = variant.board.cellCount
        kinds = variant.pieces.map(\.id)
        limit = cells * cells * (kinds.count + 1)
        var width = 1
        var reach = Self.digits.count
        while reach < limit {
            width += 1
            reach *= Self.digits.count
        }
        self.width = width
    }

    /// A letter or a digit: all a move is written with, and all a player's id may hold.
    static func isDigit(_ character: UInt8) -> Bool { value(of: character) != nil }

    private static func value(of character: UInt8) -> Int? {
        switch character {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): Int(character - UInt8(ascii: "0"))
        case UInt8(ascii: "A")...UInt8(ascii: "Z"): Int(character - UInt8(ascii: "A")) + 10
        case UInt8(ascii: "a")...UInt8(ascii: "z"): Int(character - UInt8(ascii: "a")) + 36
        default: nil
        }
    }

    /// The moves must be on the variant's board, and promote only to its pieces (`SharedGame.checked`).
    func text(for moves: [Move]) -> String {
        var text: [UInt8] = []
        text.reserveCapacity(moves.count * width)
        for move in moves {
            let promotion = move.promotion.flatMap(kinds.firstIndex).map { $0 + 1 } ?? 0
            var number = (move.from.index * cells + move.to.index) * (kinds.count + 1) + promotion
            var written = [UInt8](repeating: Self.digits[0], count: width)
            for place in (0..<width).reversed() {
                written[place] = Self.digits[number % Self.digits.count]
                number /= Self.digits.count
            }
            text += written
        }
        return String(decoding: text, as: UTF8.self)
    }

    func moves(from text: String) throws(FormatError) -> [Move] {
        let characters = Array(text.utf8)
        guard characters.count.isMultiple(of: width) else { throw .unreadableMove(String(text.suffix(width))) }
        var moves: [Move] = []
        moves.reserveCapacity(characters.count / width)
        for start in stride(from: 0, to: characters.count, by: width) {
            let written = characters[start..<start + width]
            var number = 0
            for character in written {
                guard let value = Self.value(of: character) else {
                    throw .unreadableMove(String(decoding: written, as: UTF8.self))
                }
                number = number * Self.digits.count + value
            }
            guard number < limit else { throw .unreadableMove(String(decoding: written, as: UTF8.self)) }
            let promotion = number % (kinds.count + 1)
            let tiles = number / (kinds.count + 1)
            moves.append(Move(
                from: Cell(index: tiles / cells), to: Cell(index: tiles % cells),
                promotion: promotion == 0 ? nil : kinds[promotion - 1]))
        }
        return moves
    }
}
