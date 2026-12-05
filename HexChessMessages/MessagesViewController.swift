import HexChessCore
import HexChessFormats
import HexChessUI
import Messages
import SwiftUI
import UIKit

/// What Messages talks to. Turns its events into games and bubbles; the game itself is
/// `MessagesGameModel`'s, and what each bubble means is `MessageGame`'s and `MessageBubble`'s.
///
/// Messages makes one of these for the window the person plays in, and one for every bubble in the
/// conversation (`.transcript`). A bubble's only shows that bubble, and touches nothing else.
class MessagesViewController: MSMessagesAppViewController {
    private var menuViewModel: MenuViewModel?
    /// The game in the bubble last opened, received or sent. Nil when the app was opened from the
    /// app drawer, which shows the menu.
    private var current: MessageGame?
    /// The game on screen, if one is.
    private var table: MessagesGameModel?
    private let settling = PresentationSettling()
    private let wins = WinCount(defaults: .standard)
    private var transcriptHeight: CGFloat = 200 //fallback until the transcript bubble measures itself

    override func contentSizeThatFits(_ size: CGSize) -> CGSize { //only asked within a transcript instance
        return CGSize(width: size.width, height: transcriptHeight)
    }

    // MARK: - Conversation Handling

    override func willBecomeActive(with conversation: MSConversation) {
        guard presentationStyle != .transcript else {
            super.willBecomeActive(with: conversation)
            if let message = conversation.selectedMessage, let bubble = bubble(message, in: conversation) {
                presentTranscriptView(bubble)
            }
            return
        }
        settling.begin()
        super.willBecomeActive(with: conversation)

        // A bubble was tapped, or the app was opened from the app drawer.
        current = conversation.selectedMessage.flatMap { game(in: $0, of: conversation) }
        if let current { table?.show(current) }
    }

    override func didBecomeActive(with conversation: MSConversation) {
        super.didBecomeActive(with: conversation)
        guard presentationStyle != .transcript else { return }
        settling.end()
    }

    /// A bubble was tapped while the app was open.
    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript else { return }
        show(game(in: message, of: conversation))
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript else { return }
        show(game(in: message, of: conversation))
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        guard presentationStyle != .transcript else { return super.willTransition(to: presentationStyle) }
        settling.begin()
        super.willTransition(to: presentationStyle)
        guard let conversation = activeConversation else { return } //the paired didTransition still fires and settles this

        // The menu is compact (iPhone), we do not have a game loaded, so the user is expanding the menu
        if current == nil && children.first is UIHostingController<MessagesMainMenuView> {
            withAnimation(.easeInOut(duration: 0.3)) {
                menuViewModel?.presentationStyle = presentationStyle }
            return //exit early to skip presenting the menu view again later. we want a transition! didTransition still fires to mark settled.
        }

        if presentationStyle == .expanded, let current {
            presentGame(current) //there is a game loaded, and we're switching to game view
        } else { //there is either no game loaded, or we are switching to the compact view
            presentMenuController(for: presentationStyle, with: conversation)
        }
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        guard self.presentationStyle != .transcript else { return }
        settling.end()
    }

    // MARK: - Reading bubbles

    /// The game in a bubble, for the person on this device. Nil if the bubble is not a game.
    private func game(in message: MSMessage, of conversation: MSConversation) -> MessageGame? {
        guard let url = message.url, let link = MessageLink(url: url) else {
            print("⚠️ Failed to decode HexPgn from message.")
            return nil
        }
        return MessageGame(
            link, viewerID: conversation.localParticipantIdentifier.uuidString,
            viewerSentIt: isFromMe(message, in: conversation))
    }

    /// What a bubble in the transcript shows. Worked out from that bubble alone.
    private func bubble(_ message: MSMessage, in conversation: MSConversation) -> MessageBubble? {
        guard let url = message.url, let link = MessageLink(url: url) else { return nil }
        return MessageBubble(link, isFromMe: isFromMe(message, in: conversation))
    }

    /// Sent from this device, or another of the same person's.
    private func isFromMe(_ message: MSMessage, in conversation: MSConversation) -> Bool {
        !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)
    }

    private func show(_ game: MessageGame?) {
        guard let game else { return }
        current = game
        table?.show(game)
    }

    // MARK: - Presenting

    private func presentMenuController(for presentationStyle: MSMessagesAppPresentationStyle, with conversation: MSConversation) {
        table = nil
        let viewModel = MenuViewModel(presentationStyle: presentationStyle)
        self.menuViewModel = viewModel

        let menuView = MessagesMainMenuView(viewModel: viewModel, wins: wins) { [weak self] in
            self?.createGame(conversation: conversation)
        }
        presentView(UIHostingController(rootView: menuView))
    }

    private func presentGame(_ game: MessageGame) {
        let model = MessagesGameModel(
            game,
            wins: wins,
            send: { [weak self] in self?.send($0) },
            rematch: { [weak self] in self?.requestRematch() })
        table = model
        let settling = settling
        presentView(UIHostingController(rootView: MessagesGameView(model: model, settled: settling.wait)))
    }

    private func presentTranscriptView(_ bubble: MessageBubble) {
        let transcriptView = MessagesTranscriptView(
            state: bubble,
            onHeightChange: { [weak self] height in self?.transcriptHeight = height },
            onTap: { [weak self] in self?.requestPresentationStyle(.expanded) }
        )
        presentView(UIHostingController(rootView: transcriptView))
    }

    private func presentView(_ viewController: UIViewController) {
        //dismiss any pop-up that might be open
        dismiss(animated: false) { [weak self] in
            guard let self = self else { return }
            self.removeAllChildViewControllers()

            //add the new view controller
            self.addChild(viewController)
            viewController.view.frame = self.view.bounds
            viewController.view.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(viewController.view)

            NSLayoutConstraint.activate([
                viewController.view.topAnchor.constraint(equalTo: self.view.topAnchor),
                viewController.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
                viewController.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
                viewController.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor)
            ])

            viewController.didMove(toParent: self)
        }
    }

    private func removeAllChildViewControllers() {
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
    }

    // MARK: - Sending bubbles

    /// The invitation, put in the message field for the person to send. They will play Black.
    private func createGame(conversation: MSConversation) {
        let message = MSMessage(session: MSSession())
        let layout = MSMessageTemplateLayout()
        layout.image = UIImage(named: "iMessageGameInvite")
        layout.caption = NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text")
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        message.summaryText = NSLocalizedString("Let's Play Hex Chess!", comment: "1st iMessage summary text")
        message.url = try? MessageGame.invitation(from: conversation.localParticipantIdentifier.uuidString).url()

        // Messages may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        conversation.insert(message) { @Sendable error in
            if let error = error {
                print("Error inserting message: \(error.localizedDescription)")
            }
        }
    }

    /// Sends the game, just after a move made here.
    private func send(_ game: MessageGame) {
        current = game
        guard let conversation = activeConversation, let url = try? game.link.url() else { return }
        // The same session, so Messages shows only the newest bubble of a game.
        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.layout = MSMessageLiveLayout(alternateLayout: templateLayout(for: MessageBubble(game.link, isFromMe: true)))
        message.summaryText = summary(of: game.game)
        message.url = url

        // Messages may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        conversation.send(message) { @Sendable error in
            if let error = error {
                print("Failed to send move: \(error)")
            }
        }
    }

    /// What the bubble shows where the extension cannot draw it: in a notification, or for someone
    /// without the app. Worded by the sender, for both people.
    private func templateLayout(for bubble: MessageBubble) -> MSMessageTemplateLayout {
        let layout = MSMessageTemplateLayout()
        layout.image = UIImage(named: bubble.imageName)
        switch bubble {
        case .turn(.white, _):
            layout.caption = NSLocalizedString("Hex Chess – white's turn!", comment: "iMessage caption")
        case .turn(.black, _):
            layout.caption = NSLocalizedString("Hex Chess – black's turn!", comment: "iMessage caption")
        case .won:
            layout.caption = NSLocalizedString("I won in Hex Chess!", comment: "iMessage caption")
        case .invitation, .drawn:
            layout.caption = bubble.caption
        }
        return layout
    }

    /// For example "Knight to f5": the piece a pawn became, if it promoted.
    private func summary(of game: Game) -> String? {
        guard let record = game.lastMove,
              let kind = game.variant.kind(withID: record.move.promotion ?? record.piece.kind) else { return nil }
        return String(
            format: NSLocalizedString("%@ to %@", comment: "Move summary: {Piece name} to {board position}"),
            kind.localizedName, game.board.name(of: record.move.to))
    }

    private func requestRematch() {
        guard let conversation = activeConversation else { return }
        createGame(conversation: conversation)
        self.dismiss()
        removeAllChildViewControllers()
        self.requestPresentationStyle(.compact)
    }
}
