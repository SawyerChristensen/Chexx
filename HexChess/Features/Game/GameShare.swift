#if os(iOS)
// The sheet's link preview (`activityViewControllerLinkMetadata`, which `SharedLink` leaves to
// the system) is an `LPLinkMetadata`. Without this import the app knows it only as UIKit's forward
// declaration, and a test that imports LinkPresentation finds it moved.
import LinkPresentation
#endif
import SwiftUI

/// What the game-over card's Share sends: the game's link, alone (`SharedGame`). In a message the
/// link is one bubble, with a picture of the finished board and how the game ended for its title:
/// the link's own preview, which the studio's site draws from the link
/// (`Backend/cloudflare/src/share`), as it shows one card for every invitation. Before that the
/// app sent a picture of its own, a line of words and the link, which arrived as three things
/// (Sawyer, December 2026: "why dont we just send a link that has a picture built in").
///
/// A link, so that it opens the app wherever the app is, and a page of the site anywhere else,
/// an Android phone included; an iMessage bubble would be read in Messages alone.
///
/// The system's share sheet is opened with it directly (`ShareAnchor`), not by SwiftUI's
/// `ShareLink`, which has no way to leave an app out of the sheet. The sheet's head is the
/// system's: it asks the site for the same preview a message will show.
struct GameShare {
    let link: URL
    /// The app's name and the variant's: a mail's subject.
    let subject: String

    func items() -> [Any] {
        #if os(iOS)
        [SharedLink(link: link, subject: subject)]
        #else
        [link]
        #endif
    }
}

#if os(iOS)
extension GameShare {
    /// What the share sheet would offer for a link, and a finished game has no use for: a
    /// reminder of it (Sawyer, December 2026). Reminders has no name among the system's own, so
    /// it goes by its share extension's.
    static let unwanted = [UIActivity.ActivityType("com.apple.reminders.sharingextension")]
}

/// The link as the share sheet is handed it, with a subject for a mail.
nonisolated final class SharedLink: NSObject, UIActivityItemSource {
    let link: URL
    let subject: String

    init(link: URL, subject: String) {
        self.link = link
        self.subject = subject
    }

    func activityViewControllerPlaceholderItem(_ sheet: UIActivityViewController) -> Any { link }

    func activityViewController(
        _ sheet: UIActivityViewController, itemForActivityType activity: UIActivity.ActivityType?
    ) -> Any? {
        link
    }

    func activityViewController(
        _ sheet: UIActivityViewController, subjectForActivityType activity: UIActivity.ActivityType?
    ) -> String {
        subject
    }
}
#else
/// A mail started from the Mac's share menu gets its subject from this: the menu itself has
/// nowhere to say it.
nonisolated private final class SharedSubject: NSObject, NSSharingServicePickerDelegate {
    let subject: String

    init(_ subject: String) { self.subject = subject }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        service?.subject = subject
    }
}
#endif

/// Where the share sheet opens from: the view its `Marker` stands behind, the card's Share. On an
/// iPad the sheet is a pop-up pointing at it; on the Mac, the share menu under it.
final class ShareAnchor {
    #if os(iOS)
    fileprivate weak var view: UIView?
    #else
    fileprivate weak var view: NSView?
    /// The menu keeps no hold of its delegate.
    private var subject: SharedSubject?
    #endif

    func open(_ share: GameShare) {
        guard let view else { return }
        #if os(iOS)
        // Over whatever is already over the window, or the system refuses to present.
        var presenter = view.window?.rootViewController
        while let over = presenter?.presentedViewController { presenter = over }
        let sheet = UIActivityViewController(activityItems: share.items(), applicationActivities: nil)
        sheet.excludedActivityTypes = GameShare.unwanted
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = view.bounds
        presenter?.present(sheet, animated: true)
        #else
        let subject = SharedSubject(share.subject)
        self.subject = subject
        let menu = NSSharingServicePicker(items: share.items())
        menu.delegate = subject
        menu.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        #endif
    }

    /// Behind the button that shares, the size of it: nothing to see or to press.
    #if os(iOS)
    struct Marker: UIViewRepresentable {
        let anchor: ShareAnchor

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            anchor.view = view
            return view
        }

        func updateUIView(_ view: UIView, context: Context) { anchor.view = view }
    }
    #else
    struct Marker: NSViewRepresentable {
        let anchor: ShareAnchor

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            anchor.view = view
            return view
        }

        func updateNSView(_ view: NSView, context: Context) { anchor.view = view }
    }
    #endif
}
