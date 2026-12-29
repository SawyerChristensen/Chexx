import Foundation
import HexChessCore

/// What an iMessage bubble carries in its URL. 1.x reads and writes the first three items, so
/// their names and values are permanent. `resigned` is 2.0's: 1.x passes over an item it does not
/// know, so to a friend on 1.x a resignation is the game as it stood, which for them goes on.
public struct MessageLink: Hashable, Sendable {
    /// Empty in an invitation.
    public var moves: [Move]
    public var blackPlayerID: String?
    /// The sender's move ended the game.
    public var isOver: Bool
    /// The sender gave the game up, playing this side. They made no move to do it, so the moves
    /// are those of the bubble before.
    public var resigned: Side?

    public init(moves: [Move], blackPlayerID: String?, isOver: Bool = false, resigned: Side? = nil) {
        self.moves = moves
        self.blackPlayerID = blackPlayerID
        self.isOver = isOver
        self.resigned = resigned
    }

    public var isInvitation: Bool { moves.isEmpty }

    /// The side of whoever sent the bubble: whoever resigned in it, or else whoever made its last
    /// move, an invitation counting as Black's, since whoever invites plays Black.
    public var sender: Side { resigned ?? (moves.count.isMultiple(of: 2) ? .black : .white) }

    /// Nil if the message is not a game of Hex Chess, or cannot be read.
    public init?(url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        guard let text = value("hexPgn"), let data = Data(base64Encoded: text),
              let moves = try? HexPgnV1.moves(from: Array(data)) else { return nil }
        self.moves = moves
        blackPlayerID = value("blackPlayerID")
        isOver = items.contains { $0.name == "over" }
        resigned = switch value("resigned") {
        case "white": .white
        case "black": .black
        default: nil
        }
    }

    /// Tells the game from others by its moves and who gave it up, and says nothing of who played:
    /// the same on each of a player's devices, which know the players by ids of their own.
    public var fingerprint: String? {
        guard let bytes = try? HexPgnV1.bytes(for: moves) else { return nil }
        let end: UInt8 = switch resigned { case .white: 1; case .black: 2; case nil: 0 }
        // FNV-1a, since Swift's own hashes differ at each launch. Never change it: they are kept.
        let hash = (bytes + [end]).reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return String(hash, radix: 36)
    }

    public func url() throws(FormatError) -> URL? {
        let bytes = isInvitation ? [] : try HexPgnV1.bytes(for: moves)
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: Data(bytes).base64EncodedString()),
            URLQueryItem(name: "blackPlayerID", value: blackPlayerID),
        ]
        if isOver { components.queryItems?.append(URLQueryItem(name: "over", value: "1")) }
        if let resigned {
            components.queryItems?.append(URLQueryItem(name: "resigned", value: resigned == .white ? "white" : "black"))
        }
        return components.url
    }
}
