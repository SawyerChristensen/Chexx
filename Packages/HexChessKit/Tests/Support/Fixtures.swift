import Foundation
import HexChessCore

/// What 1.x made of 200 games, recorded by 1.x's own code.
public struct V1Game: Decodable, Sendable {
    public struct Earned: Decodable, Sendable {
        public let ply: Int
        public let earned: [String]
    }

    public let hexPgn: [UInt8]
    public let notation: [String]
    /// 91 characters in cell order: "." or a piece letter, upper case for White.
    public let board: String
    public let sideToMove: String
    public let status: String
    public let winner: String?
    /// White, then Black.
    public let promotions: [Int]
    public let timesInCheck: [Int]
    public let visitedTiles: Int
    public let halfmoveClock: Int
    public let openings: [String]
    public let earnedDuring: [Earned]
    public let earnedAtEnd: [String]
}

public enum Fixtures {
    public static let v1Games: [V1Game] = try! JSONDecoder().decode([V1Game].self, from: data("v1-games.json"))

    public static func data(_ path: String) -> Data {
        let tests = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try! Data(contentsOf: tests.appending(path: "Fixtures/\(path)"))
    }
}

extension V1Game {
    /// The moves: a variant byte, then a from byte and a to byte for each move, where a promotion
    /// adds 91 to 94 to the to byte. White promotes on the last tile of a file, Black on the first.
    public var moves: [Move] {
        let pieces: [PieceKind.ID] = [.queen, .rook, .bishop, .knight]
        let ends: [[Int]] = [
            [5, 12, 20, 29, 39, 50, 60, 69, 77, 84, 90], [0, 6, 13, 21, 30, 40, 51, 61, 70, 78, 85],
        ]
        return stride(from: 1, to: hexPgn.count - 1, by: 2).map { index in
            let from = Cell(index: Int(hexPgn[index]))
            let to = Int(hexPgn[index + 1])
            guard to >= 91 else { return Move(from: from, to: Cell(index: to)) }
            let choice = (0..<4).first { ends[index / 2 % 2].contains(to - 91 - $0) }!
            return Move(from: from, to: Cell(index: to - 91 - choice), promotion: pieces[choice])
        }
    }
}
