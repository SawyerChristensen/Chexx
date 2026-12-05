#if os(iOS)
import HexChessFormats
import Messages
import MessageUI
import SwiftUI

/// Host's way into Messages: the system's compose sheet with a new game already in the text field,
/// ready to be addressed and sent, as in Pocket Poker. The game is played out in the conversation
/// from there, by the iMessage app.
///
/// It is the bubble the iMessage app's own Start Game! sends, with its picture and caption, except
/// that the app cannot know the sender's id in the conversation: it says the sender plays Black
/// another way (`MessageGame.invitationFromTheApp`).
struct MessagesInvite: UIViewControllerRepresentable {
    /// Called once the sheet is done with, with whether the invitation was sent.
    let onFinish: (_ sent: Bool) -> Void

    /// False where there is nothing to send with: no account signed in to Messages, an iPad
    /// without it, or the simulator.
    static var isAvailable: Bool { MFMessageComposeViewController.canSendText() }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = context.coordinator
        composer.message = Self.invitation()
        return composer
    }

    func updateUIViewController(_ composer: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    /// A live bubble, which the iMessage app draws; the picture and caption are for where it
    /// cannot, as in a notification. Both are the iMessage app's, from its own bundle, so they
    /// arrive in the sender's language as its own do.
    private static func invitation() -> MSMessage {
        let caption = NSLocalizedString(
            "Let's Play Hex Chess!", bundle: extensionBundle, comment: "iMessage layout text")
        let layout = MSMessageTemplateLayout()
        layout.image = UIImage(named: "iMessageGameInvite", in: extensionBundle, with: nil)
        layout.caption = caption
        let message = MSMessage(session: MSSession())
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        message.summaryText = caption
        message.url = try? MessageGame.invitationFromTheApp.url()
        return message
    }

    /// The iMessage app, inside this one.
    private static var extensionBundle: Bundle {
        Bundle.main.builtInPlugInsURL
            .map { $0.appendingPathComponent("HexChessMessages.appex") }
            .flatMap(Bundle.init(url:)) ?? .main
    }

    /// Messages tells it on the main thread, as UIKit does every view controller's delegate.
    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void

        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }

        func messageComposeViewController(
            _ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult
        ) {
            onFinish(result == .sent)
        }
    }
}
#else
import SwiftUI

/// Nowhere to text from on a Mac: Host only makes codes there.
struct MessagesInvite: View {
    let onFinish: (_ sent: Bool) -> Void

    static var isAvailable: Bool { false }

    var body: some View { EmptyView() }
}
#endif
