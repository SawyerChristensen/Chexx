import HexChessCore
import HexChessUI
import LinkPresentation
import UIKit
import XCTest
@testable import HexChess

/// What the game-over card's Share hands the share sheet (`GameShare`): the game's link, alone.
/// The picture and the title a message shows for it are the link's own preview, which the
/// studio's site draws (`Backend/cloudflare/test/unit/share.test.ts`).
@MainActor
final class GameShareTests: XCTestCase {
    private let link = URL(string: "https://owlorchard.com/hexchess/game?g=glinski&e=d")!

    /// One thing: a picture, a line and a link arrived in Messages as three.
    func testShareSendsTheLinkAlone() throws {
        let items = GameShare(link: link, subject: "Hex Chess · Gliński").items()

        XCTAssertEqual(items.count, 1)
        let shared = try XCTUnwrap(items.first as? SharedLink)
        let sheet = UIActivityViewController(activityItems: [], applicationActivities: nil)
        XCTAssertEqual(shared.activityViewController(sheet, itemForActivityType: .message) as? URL, link)
        XCTAssertEqual(shared.activityViewControllerPlaceholderItem(sheet) as? URL, link)
        XCTAssertEqual(shared.activityViewController(sheet, subjectForActivityType: .mail), "Hex Chess · Gliński")
    }

    /// The sheet's head is left to the system, which asks the site for the preview a message
    /// will show. Given a title of the app's own, the sheet would never ask.
    func testTheSheetsHeadIsTheLinksOwnPreview() {
        let shared = SharedLink(link: link, subject: "")

        XCTAssertFalse(shared.responds(to: #selector(UIActivityItemSource.activityViewControllerLinkMetadata(_:))))
    }

    func testRemindersIsLeftOutOfTheSheet() {
        XCTAssertEqual(GameShare.unwanted.map(\.rawValue), ["com.apple.reminders.sharingextension"])
    }

    /// The link a finished game's card shares is the game's own, with a mail's subject from its title.
    func testAFinishedGameSharesItsLink() throws {
        let game = try Game(.glinski, trusting: TestGames.whiteMatesInNine)
        let seats = GameSeats(
            white: GameSeat(side: .white, name: "Sam", playerID: "sam1"),
            black: GameSeat(side: .black, name: "Ada", isOpponentElsewhere: true))

        let transcript = GameTranscript(game, seats: seats, result: "Sam wins by Checkmate!")
        let share = try XCTUnwrap(transcript.link.map { GameShare(link: $0, subject: transcript.title) })

        XCTAssertEqual(
            share.link.absoluteString,
            "https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=sam1&b=Ada"
                + "&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw")
    }
}
