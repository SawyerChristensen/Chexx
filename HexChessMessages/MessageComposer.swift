import HexChessCore
import HexChessFormats
import HexChessUI
import Messages
import SwiftUI
import UIKit

/// The bubbles this app sends: an invitation, and the game after each move made here.
///
/// Each has two layouts. The live one is drawn by this app wherever it is installed
/// (`MessagesBubbleView`), worded for whoever looks at it. The other, a picture and a caption
/// that Messages draws by itself, is what a Mac, a watch, a notification and anyone without the
/// app see: worded by the sender, for both people, with the move as its caption. What 1.x reads
/// is the bubble's URL (`MessageLink`), which is 1.x's own, byte for byte.
@MainActor
struct MessageComposer {
    /// What the picture of the board is drawn in: the sender's theme.
    let theme: AppTheme

    /// The invitation. Whoever sends it plays Black.
    func invitation(from senderID: String) -> MSMessage {
        let message = MSMessage(session: MSSession())
        let layout = MSMessageTemplateLayout()
        layout.image = UIImage(named: "iMessageGameInvite")
        layout.caption = NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text")
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        message.summaryText = NSLocalizedString("Let's Play Hex Chess!", comment: "1st iMessage summary text")
        message.accessibilityLabel = layout.caption
        message.url = try? MessageGame.invitation(from: senderID).url()
        return message
    }

    /// The game, just after a move made here. In `session`, the game's own, so that Messages
    /// shows only the newest bubble of a game and folds the ones before it into a line each.
    func move(_ game: MessageGame, in session: MSSession) -> MSMessage? {
        guard let url = try? game.link.url() else { return nil }
        let message = MSMessage(session: session)
        let layout = template(for: game)
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        // What VoiceOver says of the bubble where this app does not draw it: its picture says
        // nothing.
        message.accessibilityLabel = Speech.sentences(layout.caption, layout.subcaption)
        // What a folded bubble says: the move, "Knight took pawn on f5", or that the game was
        // given up, "White wins by Resignation!".
        message.summaryText = resignation(in: game) ?? game.game.lastMoveLine
        message.url = url
        return message
    }

    private func template(for game: MessageGame) -> MSMessageTemplateLayout {
        let state = MessageBubble(game.link, isFromMe: true)
        let move = game.game.lastMoveLine
        let layout = MSMessageTemplateLayout()
        // Seen from the side of whoever it was sent to, who moves next.
        layout.image = picture(of: game.game, for: game.side.opponent) ?? UIImage(named: state.imageName)
        switch state {
        case .turn(let next, _):
            layout.caption = move
            layout.subcaption = next == .white
                ? NSLocalizedString("Hex Chess – white's turn!", comment: "iMessage caption")
                : NSLocalizedString("Hex Chess – black's turn!", comment: "iMessage caption")
        case .won:
            if let resignation = resignation(in: game) {
                // Its sender lost, by giving the game up.
                layout.caption = resignation
            } else {
                layout.caption = NSLocalizedString("I won in Hex Chess!", comment: "iMessage caption")
                layout.subcaption = move
            }
        case .drawn(let outcome):
            layout.caption = outcome.resultText(in: game.game.variant)
            layout.subcaption = move
        case .invitation:
            layout.caption = NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text")
        }
        return layout
    }

    /// "White wins by Resignation!", if the game was given up.
    private func resignation(in game: MessageGame) -> String? {
        guard let outcome = game.game.outcome, case .resignation = outcome else { return nil }
        return outcome.resultText(in: game.game.variant)
    }

    /// The board close up on the last move, as the live bubble shows it, as a picture: five wide
    /// to three tall, the shape Messages gives a bubble's picture.
    private func picture(of game: Game, for side: Side) -> UIImage? {
        let view = BoardCloseUp(game: game, side: side)
            .frame(width: 300, height: 180)
            .background(Color.white)
            .environment(\.appTheme, theme)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }
}

extension MessageBubble {
    /// The picture that stands for this bubble where the board cannot be drawn.
    var imageName: String {
        switch self {
        case .invitation, .drawn: "iMessageGameInvite"
        case .turn(let next, _): next == .white ? "whiteToMove" : "blackToMove"
        case .won(let winner, _): winner == .white ? "whiteWon" : "blackWon"
        }
    }
}
