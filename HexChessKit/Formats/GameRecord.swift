import Foundation
import HexChessCore

/// A game in the player's history: every move, which side they played, against whom, when, and how
/// it ended. A line of text, kept in a file of its own (`GameHistory`):
///
///     g=glinski&k=cpu&l=hard&s=w&t=1798540000000&u=1798540912000&e=mb&m=3Nv9Tw…
///
/// Items joined by `&`, as in a game's link (`SharedGame`), and one the reader does not know is
/// passed over:
///
/// - `g`: the variant's id.
/// - `k`: how it was played (`Opponent`): `cpu`, `pass`, `random`, `friend`, `bluetooth`,
///   `shareplay` or `messages`. `l`: the CPU's level. `c`: an online game's code.
/// - `n`, `i`: the opponent's name, ending in their flag, and their id on the server, where known.
/// - `s`: the side the player had, `w` or `b`; left out where one device played both.
/// - `t`, `u`: when it began and when it was last played, in milliseconds since 1970.
/// - `e`: how it ended, the letter before the side naming what became of that side: `m` mated,
///   `s` stalemated, `r` resigned; or `d` a draw agreed, `t` a position three times, `q` fifty
///   quiet moves. Left out for a game not finished.
/// - `m`: the moves, three characters each in Gliński's game, as a link has them (`SharedMoves`).
///
/// So a game is some 60 characters and three for every move: 420 for one of 60 moves a side, where
/// `SavedGame`'s JSON takes 1,100. Everything a list of games shows is read without playing a move.
public struct GameRecord: Hashable, Sendable, Identifiable {
    /// How a game was played, and what is kept of whom it was against.
    public enum Opponent: Hashable, Sendable {
        /// Two people sharing a device.
        case passAndPlay
        case cpu(level: String)
        /// On the server, against a stranger (Random Match) or a friend with its code.
        case online(SharedGame.Player, code: String, isRandomMatch: Bool)
        /// With someone on a device nearby, over Bluetooth, or on a FaceTime call.
        case nearby(SharedGame.Player, isSharePlay: Bool)
        /// In a conversation in Messages. With whom is not kept, nor anything that would say
        /// (Sawyer, December 2026).
        case messages
    }

    public let variant: Variant.ID
    /// Whom the game was against.
    public internal(set) var opponent: Opponent
    /// The side the player had; nil where one device played both.
    public let side: Side?
    public internal(set) var moves: [Move]
    /// How the game ended; nil for one not finished.
    public internal(set) var outcome: Outcome?
    public let startedAt: Date
    public internal(set) var playedAt: Date

    public init(
        variant: Variant.ID, opponent: Opponent, side: Side?, moves: [Move], outcome: Outcome? = nil,
        startedAt: Date, playedAt: Date
    ) {
        self.variant = variant
        self.opponent = opponent
        self.side = side
        self.moves = moves
        self.outcome = outcome
        self.startedAt = Self.date(Self.milliseconds(startedAt))
        self.playedAt = Self.date(Self.milliseconds(playedAt))
    }

    /// The name of its file: how it was played, and when it began or its code online, by which a
    /// game picked up again is the same one.
    public var id: String {
        if case .online(_, let code, _) = opponent, !code.isEmpty, code.utf8.allSatisfy(SharedMoves.isDigit) {
            return "\(opponent.filePrefix)-\(code)"
        }
        return "\(opponent.filePrefix)-\(Self.milliseconds(startedAt))"
    }

    /// The game, played again from its moves and ended as its players ended it. The moves are
    /// trusted, as a link's are: an opponent on 1.x may have made one 2.0 would not.
    public func game() throws(FormatError) -> Game {
        guard let variant = Variant.withID(variant) else { throw .unknownVariant(variant.rawValue) }
        let played: Game
        do {
            played = try Game(variant, trusting: moves)
        } catch {
            throw .unreadableMove(MoveText.text(for: error.move, in: variant))
        }
        return outcome.flatMap { played.ended($0)?.game } ?? played
    }

    static func milliseconds(_ date: Date) -> Int { Int((date.timeIntervalSince1970 * 1000).rounded()) }
    static func date(_ milliseconds: Int) -> Date { Date(timeIntervalSince1970: Double(milliseconds) / 1000) }
}

extension GameRecord.Opponent {
    /// What the files of such games begin with, so that they are found without reading the rest.
    var filePrefix: String {
        switch self {
        case .passAndPlay: "pass"
        case .cpu: "cpu"
        case .online: "online"
        case .nearby: "nearby"
        case .messages: "messages"
        }
    }
}

// MARK: - Text

extension GameRecord {
    public func text() throws(FormatError) -> String {
        guard let variant = Variant.withID(variant) else { throw .unknownVariant(variant.rawValue) }
        var items = [("g", variant.id.rawValue)]
        func add(_ player: SharedGame.Player) {
            if let name = player.name { items.append(("n", name)) }
            if let id = player.id { items.append(("i", id)) }
        }
        switch opponent {
        case .passAndPlay:
            items.append(("k", "pass"))
        case .cpu(let level):
            items += [("k", "cpu"), ("l", level)]
        case .online(let player, let code, let isRandomMatch):
            items += [("k", isRandomMatch ? "random" : "friend"), ("c", code)]
            add(player)
        case .nearby(let player, let isSharePlay):
            items.append(("k", isSharePlay ? "shareplay" : "bluetooth"))
            add(player)
        case .messages:
            items.append(("k", "messages"))
        }
        if let side { items.append(("s", Self.letter(side))) }
        items.append(("t", String(Self.milliseconds(startedAt))))
        items.append(("u", String(Self.milliseconds(playedAt))))
        if let outcome { items.append(("e", Self.text(for: outcome))) }
        items.append(("m", SharedMoves(variant).text(for: moves)))
        return items.map { "\($0)=\(Self.escaped($1))" }.joined(separator: "&")
    }

    public init(text: String) throws(FormatError) {
        var items: [Substring: String] = [:]
        for item in text.split(separator: "&") {
            let parts = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 { items[parts[0]] = Self.unescaped(parts[1]) }
        }
        guard let id = items["g"], let started = items["t"].flatMap(Int.init),
              let played = items["u"].flatMap(Int.init) else { throw .notASavedGame }
        guard let variant = Variant.withID(Variant.ID(rawValue: id)) else { throw .unknownVariant(id) }

        let player = SharedGame.Player(name: items["n"], id: items["i"])
        let opponent: Opponent = switch items["k"] {
        case "pass": .passAndPlay
        case "cpu": .cpu(level: items["l"] ?? "")
        case "random": .online(player, code: items["c"] ?? "", isRandomMatch: true)
        case "friend": .online(player, code: items["c"] ?? "", isRandomMatch: false)
        case "bluetooth": .nearby(player, isSharePlay: false)
        case "shareplay": .nearby(player, isSharePlay: true)
        case "messages": .messages
        default: throw .notASavedGame
        }
        let side: Side? = switch items["s"] {
        case "w": .white
        case "b": .black
        default: nil
        }
        self.init(
            variant: variant.id, opponent: opponent, side: side,
            moves: try SharedMoves(variant).moves(from: items["m"] ?? ""),
            outcome: try items["e"].map(Self.outcome),
            startedAt: Self.date(started), playedAt: Self.date(played))
    }

    private static func letter(_ side: Side) -> String { side == .white ? "w" : "b" }

    private static func text(for outcome: Outcome) -> String {
        switch outcome {
        case .checkmate(let winner): "m" + letter(winner.opponent)
        case .stalemate(let winner): "s" + letter(winner.opponent)
        case .resignation(let winner): "r" + letter(winner.opponent)
        case .agreement: "d"
        case .repetition: "t"
        case .quietMoveLimit: "q"
        }
    }

    private static func outcome(from text: String) throws(FormatError) -> Outcome {
        switch text {
        case "mw": .checkmate(winner: .black)
        case "mb": .checkmate(winner: .white)
        case "sw": .stalemate(by: .black)
        case "sb": .stalemate(by: .white)
        case "rw": .resignation(winner: .black)
        case "rb": .resignation(winner: .white)
        case "d": .agreement
        case "t": .repetition
        case "q": .quietMoveLimit
        default: throw .notASavedGame
        }
    }

    /// Only what would end an item early: a file is no address, so a name stays as it is written.
    private static func escaped(_ value: String) -> String {
        value.replacingOccurrences(of: "%", with: "%25").replacingOccurrences(of: "&", with: "%26")
    }

    private static func unescaped(_ value: Substring) -> String {
        value.replacingOccurrences(of: "%26", with: "&").replacingOccurrences(of: "%25", with: "%")
    }
}
