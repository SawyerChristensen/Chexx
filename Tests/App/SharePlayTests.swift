import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// A game over a FaceTime call, with the call in memory: starting it, the other joining, what the
/// board takes, the next game's sides, and someone going from the call. The real call
/// (`GroupActivityCall`, `SharePlayLink`) only two phones can test.
@MainActor
final class SharePlayTests: XCTestCase {

    func testOnePressStartsAGameForBothOnTheCall() async {
        let call = FakeCall()
        let (sam, ada) = (call.lobby(name: "Sam"), call.lobby(name: "Ada"))
        XCTAssertTrue(sam.isOnCall)

        sam.start()
        XCTAssertFalse(sam.isIdle, "something is being waited for at once")
        await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }

        XCTAssertTrue(sam.startedHere)
        XCTAssertFalse(ada.startedHere)
        XCTAssertEqual(sam.match?.opponentName, "Ada")
        XCTAssertEqual(ada.match?.opponentName, "Sam")
        XCTAssertNotEqual(sam.match?.side, ada.match?.side)
        XCTAssertEqual(sam.match?.isSharePlay, true)
    }

    func testTheBoardTakesTheGameAndTheNextOneSwapsSides() async throws {
        let call = FakeCall()
        let (sam, ada) = (call.lobby(), call.lobby())
        XCTAssertNil(sam.take(), "nothing to take before a game")
        sam.start()
        await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }
        let first = try XCTUnwrap(sam.take())
        _ = ada.take()
        XCTAssertNil(sam.match)

        // Either of them may ask for the next one, and each gives the other side.
        var side = first.side
        for starter in [ada, sam, ada] {
            starter.start()
            await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }
            let next = try XCTUnwrap(sam.take())
            _ = ada.take()
            XCTAssertEqual(next.side, side.opponent)
            side = next.side
        }
    }

    func testMovesAndAResignationCrossTheCall() async throws {
        let call = FakeCall()
        let (sam, ada) = (call.lobby(), call.lobby())
        sam.start()
        await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }
        let (a, b) = (try XCTUnwrap(sam.take()), try XCTUnwrap(ada.take()))
        let (white, black) = a.side == .white ? (a, b) : (b, a)
        let move = try XCTUnwrap(Game(.glinski).position.legalMoves().first)

        white.send([move])
        await call.settle { black.moves == [move] }

        black.resign()
        await call.settle { white.resigned == .black }
    }

    func testSomeoneGoneFromTheCallHasLeftUntilTheyAreHeardAgain() async throws {
        let call = FakeCall()
        let (sam, ada) = (call.lobby(), call.lobby())
        sam.start()
        await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }
        let (a, b) = (try XCTUnwrap(sam.take()), try XCTUnwrap(ada.take()))

        call.links[0].onGone?(b.token)
        XCTAssertTrue(a.opponentLeft)

        // Back: the call says someone has arrived, and both say who they are again.
        call.links[0].onLink?()
        call.links[1].onLink?()
        await call.settle { !a.opponentLeft }
    }

    func testTheCallEndingLeavesAWaitingGameWithNothingToWaitFor() async {
        let call = FakeCall()
        let sam = call.lobby()
        sam.start()
        await call.settle { sam.match != nil }
        XCTAssertFalse(sam.isIdle)

        call.links[0].onTrouble?(.ended)

        XCTAssertTrue(sam.isIdle)
    }

    func testCancellingLeavesTheGame() async {
        let call = FakeCall()
        let (sam, ada) = (call.lobby(), call.lobby())
        sam.start()
        await call.settle { sam.match?.isPaired == true && ada.match?.isPaired == true }

        sam.cancel()

        XCTAssertNil(sam.match)
        XCTAssertTrue(sam.isIdle)
        await call.settle { ada.match?.opponentLeft == true }
    }

    func testACallThatWillNotStartAGameIsGivenUp() async {
        let call = FakeCall()
        call.refuses = true
        let sam = call.lobby()

        sam.start()
        await call.settle { sam.isIdle }

        XCTAssertNil(sam.match)
    }

    /// A third person on a group call finds both seats taken.
    func testAThirdOnTheCallFindsTheSeatsTaken() async {
        let call = FakeCall()
        let (sam, ada, kim) = (call.lobby(), call.lobby(), call.lobby())

        sam.start()
        await call.settle {
            let matches = [sam.match, ada.match, kim.match].compactMap { $0 }
            return matches.filter(\.isPaired).count == 2 && matches.contains { !$0.isPaired && $0.isFull }
        }
    }

    /// Close Hexcounters is for Bluetooth, not for a friend who may be anywhere.
    func testAWinOverSharePlayEarnsNoBluetoothAchievement() {
        let achievements = SpyAchievementService()
        let players = Players(white: .person, black: .remote)
        func win(isSharePlay: Bool) {
            let match = NearbyMatch(
                name: nil, variant: .glinski, link: NearbyAir().link(), isSharePlay: isSharePlay)
            NearbyReaction(match: match, players: players, achievements: achievements)
                .handle(.ended(.resignation(winner: .white)), in: Game(.glinski))
        }

        win(isSharePlay: true)
        XCTAssertEqual(achievements.unlocked, [])
        win(isSharePlay: false)
        XCTAssertEqual(achievements.unlocked, [.closeHexcounters])
    }
}

/// A FaceTime call in memory: a game anyone on it starts comes in for everyone on it, each with a
/// link into a room of its own.
@MainActor
private final class FakeCall {
    var refuses = false
    /// The links of the latest game, in the order the lobbies joined the call.
    private(set) var links: [AirLink] = []
    private var phones: [Phone] = []
    private var air = NearbyAir()

    private final class Phone: FaceTimeCall {
        weak var call: FakeCall?
        var onEligibility: ((Bool) -> Void)?
        var onGame: ((any NearbyLink) -> Void)?

        init(_ call: FakeCall) { self.call = call }
        func listen() { onEligibility?(true) }
        func startGame() async -> Bool { call?.startGame() ?? false }
    }

    func lobby(name: String? = nil) -> SharePlayLobby {
        let phone = Phone(self)
        phones.append(phone)
        return SharePlayLobby(call: phone, name: { name })
    }

    private func startGame() -> Bool {
        guard !refuses else { return false }
        air = NearbyAir()
        links = phones.map { _ in air.link() }
        for (phone, link) in zip(phones, links) { phone.onGame?(link) }
        return true
    }

    /// Waits for what the phones say to each other to bring `condition` about.
    func settle(
        file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool
    ) async {
        for _ in 0..<2000 {
            if condition() { return }
            await air.settle()
            try? await Task.sleep(for: .milliseconds(2))
        }
        XCTFail("it never came about", file: file, line: line)
    }
}
