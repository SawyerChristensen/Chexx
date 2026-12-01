import Foundation
import HexChessCore

/// A game in progress, as kept in a file. Reads every format the app has ever written and writes
/// the newest.
public struct SavedGame: Hashable, Sendable {
    public enum Opponent: Hashable, Sendable {
        /// Two people sharing a device.
        case passAndPlay
        case cpu(side: Side, level: String)
    }

    public var variant: Variant.ID
    /// The rules the game began under. Not raised when it is continued under newer ones, because
    /// its earlier moves may not be legal under those.
    public var rulesRevision: Int
    public var moves: [Move]
    public var opponent: Opponent
    public var savedAt: Date

    public init(
        variant: Variant.ID, rulesRevision: Int, moves: [Move], opponent: Opponent, savedAt: Date
    ) {
        self.variant = variant
        self.rulesRevision = rulesRevision
        self.moves = moves
        self.opponent = opponent
        self.savedAt = savedAt
    }

    /// Replays the moves. Games begun under older rules are trusted rather than checked.
    public func game() throws -> Game {
        guard let variant = Variant.withID(variant) else {
            throw FormatError.unknownVariant(variant.rawValue)
        }
        return rulesRevision < variant.rulesRevision
            ? try Game(variant, trusting: moves)
            : try Game(variant, replaying: moves)
    }
}

// MARK: - Files

extension SavedGame {
    /// 1.x files had no number. 2.0 writes 2.
    public static let newestFormat = 2

    /// - Parameter legacyOpponent: whom a 1.x file was played against, since the file does not say.
    ///   1.x kept the two kinds in differently named files. A CPU's side is read from the file.
    public init(data: Data, legacyOpponent: Opponent) throws {
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw FormatError.notASavedGame
        }
        switch header.format {
        case nil: self = try Self.readV1(data, legacyOpponent)
        case 2: self = try Self.readV2(data)
        case let format?: throw FormatError.newerFormat(format)
        }
    }

    public func data() throws -> Data {
        guard let variant = Variant.withID(variant) else {
            throw FormatError.unknownVariant(variant.rawValue)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(FileV2(self, in: variant))
    }

    private struct Header: Decodable {
        let format: Int?
    }

    private static func decode<File: Decodable>(_ type: File.Type, _ data: Data) throws -> File {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let file = try? decoder.decode(type, from: data) else { throw FormatError.notASavedGame }
        return file
    }
}

// MARK: - Version 1

extension SavedGame {
    /// What 1.x wrote. `cpuColor` is missing from pass-and-play files, and from files older than
    /// 1.5, whose CPU was always Black.
    private struct FileV1: Decodable {
        let date: Date
        let hexPgn: [UInt8]
        let cpuColor: String?
    }

    private static func readV1(_ data: Data, _ legacyOpponent: Opponent) throws -> SavedGame {
        let file = try decode(FileV1.self, data)
        var opponent = legacyOpponent
        if case .cpu(_, let level) = legacyOpponent {
            opponent = .cpu(side: file.cpuColor == "white" ? .white : .black, level: level)
        }
        return SavedGame(
            variant: "glinski", rulesRevision: 1, moves: try HexPgnV1.moves(from: file.hexPgn),
            opponent: opponent, savedAt: file.date)
    }
}

// MARK: - Version 2

extension SavedGame {
    private struct FileV2: Codable {
        struct CPU: Codable {
            let side: String
            let level: String
        }

        let format: Int
        let variant: String
        let rules: Int
        let moves: [String]
        /// Missing for pass-and-play.
        let cpu: CPU?
        let savedAt: Date

        init(_ game: SavedGame, in variant: Variant) {
            format = SavedGame.newestFormat
            self.variant = game.variant.rawValue
            rules = game.rulesRevision
            moves = game.moves.map { MoveText.text(for: $0, in: variant) }
            savedAt = game.savedAt
            if case .cpu(let side, let level) = game.opponent {
                cpu = CPU(side: side == .white ? "white" : "black", level: level)
            } else {
                cpu = nil
            }
        }
    }

    private static func readV2(_ data: Data) throws -> SavedGame {
        let file = try decode(FileV2.self, data)
        guard let variant = Variant.withID(Variant.ID(rawValue: file.variant)) else {
            throw FormatError.unknownVariant(file.variant)
        }
        return SavedGame(
            variant: variant.id,
            rulesRevision: file.rules,
            moves: try file.moves.map { try MoveText.move(from: $0, in: variant) },
            opponent: file.cpu.map { .cpu(side: $0.side == "white" ? .white : .black, level: $0.level) }
                ?? .passAndPlay,
            savedAt: file.savedAt)
    }
}
