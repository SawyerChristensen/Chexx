import HexChessCore
import HexChessFormats
import HexChessUI
import Messages
import SwiftUI
import UIKit

/// What Messages talks to. Turns its events into games and bubbles; the window is
/// `MessagesSceneModel`'s to keep and `MessagesScene`'s to draw, the game `MessagesGameModel`'s,
/// and what each bubble means `MessageGame`'s and `MessageBubble`'s.
///
/// Messages makes one of these for the window the person plays in, and one for every bubble in the
/// conversation (`.transcript`). A bubble's only shows that bubble, and touches nothing else.
class MessagesViewController: MSMessagesAppViewController {
    /// The window, once it has been shown. A bubble's controller has none.
    private var scene: MessagesSceneModel?
    /// The session of the game on the table, which every bubble of that game is sent in.
    private var session: MSSession?
    /// The invitation in the message field, while it waits to be sent.
    private var stagedInvitation: MSMessage?
    private let settling = PresentationSettling()
    private let wins = WinCount(defaults: .standard)

    /// Messages makes this controller by its class name (`NSExtensionPrincipalClass`), with a
    /// clear view; the window and the bubbles stand on the conversation's white, or black in dark
    /// mode.
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }

    /// Only asked of a bubble's controller.
    override func contentSizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: MessagesBubbleView.height)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let scene else { return }
        scene.windowPlaced(
            on: view.window?.windowScene?.screen.bounds.size ?? scene.screen,
            statusColumnDepth: view.statusColumnDepth)
    }

    // MARK: - Conversation Handling

    override func willBecomeActive(with conversation: MSConversation) {
        guard presentationStyle != .transcript else {
            super.willBecomeActive(with: conversation)
            showBubble(of: conversation)
            return
        }
        settling.begin()
        super.willBecomeActive(with: conversation)

        let scene = scene ?? makeScene()
        scene.windowChanged(isExpanded: presentationStyle == .expanded)
        // A bubble was tapped, or the app was opened from the app drawer.
        let selected = conversation.selectedMessage
        let opened = selected.flatMap { game(in: $0, of: conversation) }
        if let selected, let opened, isBehindTheTable(selected, opened) {
            // Coming back to a game this device has moved in since its bubble was opened.
        } else {
            session = selected?.session
            scene.show(opened)
        }
        #if DEBUG
        if selected == nil, let trial = MessagesTrial.game { scene.show(trial) }
        #endif
    }

    override func didBecomeActive(with conversation: MSConversation) {
        super.didBecomeActive(with: conversation)
        guard presentationStyle != .transcript else { return }
        settling.end()
    }

    /// A bubble was tapped while the app was open.
    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript else { return }
        show(message, of: conversation)
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript else { return }
        show(message, of: conversation)
    }

    /// The person sent what was in the message field: the invitation made here, if one waited.
    override func didStartSending(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript else { return }
        invitationSent(message, in: conversation)
    }

    /// The invitation made here went, by the message field's Send or by Start Game pressed again:
    /// its game is on the table. Once, whichever of the two Messages reports first.
    private func invitationSent(_ message: MSMessage, in conversation: MSConversation) {
        guard let scene, scene.invitationWaits,
              let url = message.url, let link = MessageLink(url: url), link.isInvitation,
              let game = MessageGame(
                link, viewerID: conversation.localParticipantIdentifier.uuidString, viewerSentIt: true)
        else { return }
        stagedInvitation = nil
        session = message.session
        scene.invitationSent(game)
    }

    /// The person deleted what was in the message field: the invitation made here, or a move
    /// that Messages would not send by itself.
    override func didCancelSending(_ message: MSMessage, conversation: MSConversation) {
        guard presentationStyle != .transcript, let scene else { return }
        if scene.invitationWaits {
            stagedInvitation = nil
            scene.invitationCancelled()
        } else if let table = scene.table, let cancelled = game(in: message, of: conversation),
                  !cancelled.game.moves.isEmpty, cancelled.game.moves == table.thread.game.moves {
            // The conversation never had that move, so the table would be a move ahead of every
            // bubble and `isBehindTheTable` would refuse them all. The table is cleared, and the
            // bubble opens the game again as it was. Not for an invitation, which has no moves: one
            // left in the field after Start Game sent it went, and its game stays on the table.
            table.lastMoveWasNotSent()
            scene.show(nil)
        }
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        guard presentationStyle != .transcript else { return super.willTransition(to: presentationStyle) }
        settling.begin()
        super.willTransition(to: presentationStyle)
        // The board sets off with the window: `MessagesScene` glides it from one place to the other.
        scene?.windowChanged(isExpanded: presentationStyle == .expanded)
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        guard self.presentationStyle != .transcript else { return }
        scene?.windowChanged(isExpanded: presentationStyle == .expanded)
        settling.end()
    }

    // MARK: - Reading bubbles

    /// The game in a bubble, for the person on this device. Nil if the bubble is not a game.
    private func game(in message: MSMessage, of conversation: MSConversation) -> MessageGame? {
        guard let url = message.url, let link = MessageLink(url: url) else { return nil }
        return MessageGame(
            link, viewerID: conversation.localParticipantIdentifier.uuidString,
            viewerSentIt: isFromMe(message, in: conversation))
    }

    /// Sent from this device, or another of the same person's.
    private func isFromMe(_ message: MSMessage, in conversation: MSConversation) -> Bool {
        !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)
    }

    /// Messages goes on naming the bubble that was opened after a move made here has replaced it.
    /// Shown again, it would put the board back to before that move, to be made twice.
    private func isBehindTheTable(_ message: MSMessage, _ game: MessageGame) -> Bool {
        guard let session, message.session == session, let table = scene?.table else { return false }
        let played = table.thread.game.moves, opened = game.game.moves
        return played.count > opened.count && Array(played.prefix(opened.count)) == opened
    }

    private func show(_ message: MSMessage, of conversation: MSConversation) {
        guard let game = game(in: message, of: conversation) else { return }
        session = message.session
        scene?.show(game)
    }

    // MARK: - Presenting

    /// The window: made once, and kept for as long as Messages keeps this controller.
    private func makeScene() -> MessagesSceneModel {
        wins.leaveForTheApp()
        let settling = settling
        let scene = MessagesSceneModel(
            isExpanded: presentationStyle == .expanded,
            screen: (view.window?.windowScene?.screen ?? .main).bounds.size,
            wins: wins,
            history: MessagesHistory(GameHistory(appGroup: SharedSetting.appGroup)),
            // Made here, for the window alone: a bubble's controller plays nothing.
            sounds: SoundEffects(),
            actions: .init(
                invite: { [weak self] in self?.stageInvitation() },
                sendInvitation: { [weak self] in self?.sendStagedInvitation() },
                send: { [weak self] in self?.send($0) },
                expand: { [weak self] in self?.requestPresentationStyle(.expanded) },
                settled: settling.wait))
        self.scene = scene
        #if DEBUG
        if MessagesTrial.showsBubbles {
            host(MessagesTrial.Bubbles().themed())
            return scene
        }
        #endif
        host(MessagesScene(scene: scene).themed())
        return scene
    }

    /// What a bubble in the transcript shows. Worked out from that bubble alone.
    private func showBubble(of conversation: MSConversation) {
        guard let message = conversation.selectedMessage, let url = message.url,
              let link = MessageLink(url: url),
              let bubble = MessagesBubble(link, isFromMe: isFromMe(message, in: conversation)) else { return }
        let view = MessagesBubbleView(bubble: bubble) { [weak self] in
            self?.requestPresentationStyle(.expanded)
        }
        host(view.themed())
    }

    /// Fills this controller's view with `content`, in place of whatever it showed.
    private func host(_ content: some View) {
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        let hosting = UIHostingController(rootView: content)
        hosting.view.backgroundColor = .clear
        addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        hosting.didMove(toParent: self)
    }

    // MARK: - Sending bubbles

    private var composer: MessageComposer {
        MessageComposer(theme: .chosen(in: .appGroup))
    }

    /// The invitation, put in the message field for the person to send, which they can only do
    /// with the window in the keyboard's place. They will play Black.
    private func stageInvitation() {
        guard let conversation = activeConversation else {
            scene?.invitationCancelled()
            return
        }
        session = nil
        let message = composer.invitation(from: conversation.localParticipantIdentifier.uuidString)
        stagedInvitation = message
        // Messages may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        conversation.insert(message) { @Sendable [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in
                self?.stagedInvitation = nil
                self?.scene?.invitationCancelled()
            }
        }
        if presentationStyle == .expanded { requestPresentationStyle(.compact) }
    }

    /// Start Game pressed again: the invitation in the message field is sent, the same message,
    /// so that it leaves the field as the field's own Send would take it. If Messages will not
    /// send it (the simulator never does), it stays there, for the person to send.
    private func sendStagedInvitation() {
        guard let conversation = activeConversation, let message = stagedInvitation else { return }
        // Messages may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        conversation.send(message) { @Sendable [weak self] error in
            guard error == nil else { return }
            Task { @MainActor in self?.stagedInvitationWent() }
        }
    }

    /// Messages sent the invitation that was in the message field.
    private func stagedInvitationWent() {
        guard let conversation = activeConversation, let message = stagedInvitation else { return }
        invitationSent(message, in: conversation)
    }

    /// Sends the game, just after a move made here.
    private func send(_ game: MessageGame) {
        guard let conversation = activeConversation else { return }
        // The game's own session, so Messages shows only the newest bubble of a game.
        let session = session ?? conversation.selectedMessage?.session ?? MSSession()
        self.session = session
        guard let message = composer.move(game, in: session) else { return }
        // Messages may answer off the main thread; `@Sendable` keeps Swift 6 from assuming otherwise.
        conversation.send(message) { @Sendable [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in self?.stage(game) }
        }
    }

    /// Messages would not send the move by itself: it goes in the message field, for the person
    /// to send, so that the move is not lost.
    private func stage(_ game: MessageGame) {
        guard let conversation = activeConversation, let session,
              let message = composer.move(game, in: session) else { return }
        conversation.insert(message) { @Sendable _ in }
        if presentationStyle == .expanded { requestPresentationStyle(.compact) }
    }
}
