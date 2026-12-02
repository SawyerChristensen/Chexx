import Foundation
import HexChessCore
import HexChessFormats
import HexChessTestSupport
import Testing

/// The URLs here were built the way 1.x builds them.
@Suite struct MessageLinkTests {
    func urlFrom1x(_ hexPgn: [UInt8], over: Bool) -> URL {
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: Data(hexPgn).base64EncodedString()),
            URLQueryItem(name: "blackPlayerID", value: "6F9619FF-8B86-D011-B42D-00CF4FC964FF"),
        ]
        if over { components.queryItems?.append(URLQueryItem(name: "over", value: "1")) }
        return components.url!
    }

    @Test func writesWhat1xWrites() throws {
        for (index, v1) in Fixtures.v1Games.enumerated() {
            let url = urlFrom1x(v1.hexPgn, over: index.isMultiple(of: 2))
            let link = try #require(MessageLink(url: url))
            #expect(link.moves == v1.moves)
            #expect(link.isOver == index.isMultiple(of: 2))
            #expect(link.blackPlayerID == "6F9619FF-8B86-D011-B42D-00CF4FC964FF")
            #expect(try link.url() == url)
        }
    }

    @Test func anInvitationHasAnEmptyGame() throws {
        let url = urlFrom1x([], over: false)
        let link = try #require(MessageLink(url: url))
        #expect(link.isInvitation)
        #expect(try link.url() == url)
    }

    @Test(arguments: ["https://example.com", "?hexPgn=!!!", "?blackPlayerID=1", "?hexPgn=Cw=="])
    func otherMessagesAreNotGames(text: String) {
        #expect(MessageLink(url: URL(string: text)!) == nil)
    }
}
