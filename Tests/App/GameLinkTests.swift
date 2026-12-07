import Foundation
import XCTest
@testable import HexChess

/// A game's invite link (`GameLink`): what Share Code sends, and which links the app takes a code
/// from. The site's association file and its rewrite name the same addresses, `/hexchess/join/*`
/// (OwlOrchardWebsite's `tools/build.py`, `HEXCHESS_INVITE_PATH`).
@MainActor
final class GameLinkTests: XCTestCase {
    func testAGamesLinkIsOnTheStudiosSite() {
        XCTAssertEqual(GameLink.url(for: "QWERTY").absoluteString, "https://owlorchard.com/hexchess/join/QWERTY")
    }

    func testTheCodeComesBackOutOfItsLink() {
        XCTAssertEqual(GameLink.code(from: GameLink.url(for: "QWERTY")), "QWERTY")
    }

    /// Typed or passed on by hand, a link may be in another case, or end in a slash.
    func testALinkIsReadInAnyCaseAndWithATrailingSlash() {
        XCTAssertEqual(GameLink.code(from: url("https://owlorchard.com/hexchess/join/qwerty")), "QWERTY")
        XCTAssertEqual(GameLink.code(from: url("https://OwlOrchard.com/hexchess/join/QWERTY/")), "QWERTY")
    }

    func testAnythingButAnInviteIsLeftAlone() {
        let others = [
            "https://owlorchard.com/hex-chess",
            "https://owlorchard.com/hexchess",
            "https://owlorchard.com/hexchess/join",
            "https://owlorchard.com/hexchess/QWERTY",
            "https://owlorchard.com/hexchess/join/QWERTY/more",
            "https://owlorchard.com/hexchess/join/QWERT",
            "https://owlorchard.com/hexchess/join/QWERTYU",
            "https://owlorchard.com/hexchess/join/QWE2TY",
            "http://owlorchard.com/hexchess/join/QWERTY",
            "https://hexchess.owlorchard.com/hexchess/join/QWERTY",
            "https://pocketpoker.app/t/ABC234",
            "com.googleusercontent.apps.123:/oauth2redirect",
        ]
        for other in others {
            XCTAssertNil(GameLink.code(from: url(other)), other)
        }
    }

    private func url(_ string: String) -> URL {
        URL(string: string)!
    }
}
