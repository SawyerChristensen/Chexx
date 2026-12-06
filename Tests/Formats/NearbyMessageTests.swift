import Foundation
import HexChessFormats
import Testing

@Suite struct NearbyMessageTests {
    @Test func aMessageReadsBackAsItWasWritten() throws {
        let hello = NearbyMessage(
            .hello, from: "a1", number: 3, partner: "b2", seen: 2, name: "Zoë", variant: "glinski",
            variants: ["glinski", "mccooey"])
        #expect(NearbyMessage(hello.data) == hello)

        let moves = NearbyMessage(.moves, from: "a1", partner: "b2", moves: ["f5-f6", "f7-f6", "e4-e5=queen"])
        #expect(NearbyMessage(moves.data) == moves)
    }

    /// Giving the game up carries the game, as a move does, so the last move is never lost to it.
    @Test func aResignationCarriesTheMovesBeforeIt() throws {
        let resign = NearbyMessage(.resign, from: "a1", partner: "b2", moves: ["f5-f6", "f7-f6"])
        let read = try #require(NearbyMessage(resign.data))

        #expect(read == resign)
        #expect(read.kind == .resign)
        #expect(read.moves == ["f5-f6", "f7-f6"])
        #expect(String(decoding: resign.data, as: UTF8.self).contains(#""kind":"resign""#))
    }

    @Test func aPhotoOfTheMostItMayBeFitsInItsPieces() throws {
        let photo = NearbyMessage(
            .photo, from: "a1", partner: "b2", photo: Data(repeating: 0xff, count: NearbyMessage.photoLimit))
        let pieces = NearbyPieces.split(photo.data, number: 1, limit: 180)
        var assembly = NearbyPieces.Assembly()
        let whole = pieces.compactMap { assembly.add($0) }
        #expect(whole.map { NearbyMessage($0) } == [photo])
    }

    /// A later version may say more; this one reads what it knows and skips the rest.
    @Test func whatALaterVersionAddsIsSkipped() throws {
        let data = Data(#"{"kind":"bye","sender":"a1","partner":"b2","clock":12}"#.utf8)
        #expect(NearbyMessage(data) == NearbyMessage(.bye, from: "a1", partner: "b2"))
    }

    @Test func whatIsNotAMessageIsNothing() {
        #expect(NearbyMessage(Data("hello".utf8)) == nil)
        #expect(NearbyMessage(Data(#"{"kind":"rematch","sender":"a1"}"#.utf8)) == nil)
    }

    @Test(arguments: [0, 1, 176, 177, 178, 1_000])
    func aMessageCutIntoPiecesComesBackWhole(length: Int) {
        let data = Data((0..<length).map { UInt8(truncatingIfNeeded: $0 * 7) })
        let pieces = NearbyPieces.split(data, number: 9, limit: 180)
        #expect(pieces.allSatisfy { $0.count <= 180 })
        #expect(pieces.count == max(1, Int((Double(length) / 177).rounded(.up))))

        var assembly = NearbyPieces.Assembly()
        let heard = pieces.map { assembly.add($0) }
        #expect(heard.dropLast().allSatisfy { $0 == nil })
        #expect(heard.last! == data)
    }

    /// A message cut off part way, by a link that dropped, is forgotten when the next one starts.
    @Test func aMessageCutOffIsDroppedForTheNext() {
        let first = NearbyPieces.split(Data(repeating: 1, count: 400), number: 1, limit: 180)
        let second = NearbyPieces.split(Data(repeating: 2, count: 400), number: 2, limit: 180)
        var assembly = NearbyPieces.Assembly()
        #expect(assembly.add(first[0]) == nil)
        #expect(second.dropLast().allSatisfy { assembly.add($0) == nil })
        #expect(assembly.add(second.last!) == Data(repeating: 2, count: 400))
    }
}
