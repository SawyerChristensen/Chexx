import Foundation
import HexChessCore

/// What an iMessage bubble carries in its URL. 1.x reads and writes the same three items, so their
/// names and values are permanent.
public struct MessageLink: Hashable, Sendable {
    /// Empty in an invitation.
    public var moves: [Move]
    public var blackPlayerID: String?
    /// The sender's move ended the game.
    public var isOver: Bool

    public init(moves: [Move], blackPlayerID: String?, isOver: Bool = false) {
        self.moves = moves
        self.blackPlayerID = blackPlayerID
        self.isOver = isOver
    }

    public var isInvitation: Bool { moves.isEmpty }

    /// Nil if the message is not a game of Hex Chess, or cannot be read.
    public init?(url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        guard let text = value("hexPgn"), let data = Data(base64Encoded: text),
              let moves = try? HexPgnV1.moves(from: Array(data)) else { return nil }
        self.moves = moves
        blackPlayerID = value("blackPlayerID")
        isOver = items.contains { $0.name == "over" }
    }

    public func url() throws(FormatError) -> URL? {
        let bytes = isInvitation ? [] : try HexPgnV1.bytes(for: moves)
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: Data(bytes).base64EncodedString()),
            URLQueryItem(name: "blackPlayerID", value: blackPlayerID),
        ]
        if isOver { components.queryItems?.append(URLQueryItem(name: "over", value: "1")) }
        return components.url
    }
}
