#if DEBUG
import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// For trying the iMessage app in the simulator, whose Messages never draws a bubble this app
/// made and has nobody to play against. Debug builds only, and only when asked, by a file in the
/// App Group's folder, which nothing on a phone writes:
///
///     xcrun simctl get_app_container <udid> SawyerChristensen.Chexx groups    # prints the folder
///     echo game > <that folder>/MessagesTrial.txt
///
/// `game` (a game on the table, this device to move), `white` (the same, this device playing
/// White), `check`, `waiting`, `over`, `resigned` (the other person gave the game up), or
/// `bubbles` (the bubbles themselves, in the window, as the conversation would show them). Read
/// when the app is opened in Messages; delete the file to have the app as it ships.
enum MessagesTrial {
    private static var asked: String? {
        let folder = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SharedSetting.appGroup)
        guard let file = folder?.appendingPathComponent("MessagesTrial.txt"),
              let words = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return words.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// White mates in nine: 6. Bxk7 captures, and 9. Nxi7 mates.
    private static let mate = [
        "e4 e5", "d9 g9", "h1 f4", "i8 h8", "d3 d5", "c8 d8", "i2 i4", "d8 e8", "g4 g5",
        "g7 g6", "f3 k7", "e8 i5", "k7 h8", "f9 h8", "f4 g6", "i5 h6", "g6 i7",
    ]

    private static func link(after plies: Int, resigned: Side? = nil) -> MessageLink {
        let variant = MessageGame.variant
        let moves = mate.prefix(plies).compactMap {
            try? MoveText.move(from: $0.replacingOccurrences(of: " ", with: "-"), in: variant)
        }
        let game = try? Game(variant, trusting: moves)
        return MessageLink(
            moves: moves, blackPlayerID: "black", isOver: game?.outcome?.winner != nil, resigned: resigned)
    }

    /// The game to put on the table, if one was asked for.
    static var game: MessageGame? {
        switch asked {
        case "game": MessageGame(link(after: 11), viewerID: "black", viewerSentIt: false)
        case "white": MessageGame(link(after: 12), viewerID: "white", viewerSentIt: false)
        case "check": MessageGame(link(after: 13), viewerID: "black", viewerSentIt: false)
        case "waiting": MessageGame(link(after: 12), viewerID: "black", viewerSentIt: true)
        case "over": MessageGame(link(after: 17), viewerID: "black", viewerSentIt: false)
        case "resigned": MessageGame(link(after: 11, resigned: .white), viewerID: "black", viewerSentIt: false)
        default: nil
        }
    }

    static var showsBubbles: Bool { asked == "bubbles" }

    /// Each kind of bubble, as the person who received it and as the person who sent it see it.
    struct Bubbles: View {
        private let bubbles: [(MessageLink, Bool)] = [
            (MessageGame.invitation(from: "black"), false), (MessageGame.invitation(from: "black"), true),
            (link(after: 1), false), (link(after: 11), true),
            (link(after: 12), false), (link(after: 13), false),
            (link(after: 17), false), (link(after: 17), true),
            (link(after: 11, resigned: .white), false), (link(after: 11, resigned: .white), true),
        ]

        var body: some View {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(Array(bubbles.enumerated()), id: \.offset) { _, entry in
                        if let bubble = MessagesBubble(entry.0, isFromMe: entry.1) {
                            MessagesBubbleView(bubble: bubble, open: {})
                                .frame(width: 280, height: MessagesBubbleView.height)
                                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                                .frame(maxWidth: .infinity, alignment: entry.1 ? .trailing : .leading)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemBackground))
        }
    }
}
#endif
