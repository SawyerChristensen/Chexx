import XCTest
import HexChessKit
@testable import HexChess

/// Compatibility tests for save files written by *shipped* versions of the app.
///
/// This is the highest-stakes property of the whole refactor: a player who updates must not
/// lose the game they had in progress. A save is a JSON object of `date`, `hexPgn` and
/// `cpuColor`, and Phase 2 changed `cpuColor`'s Swift type from `String?` to `PieceColor?`.
/// That stays compatible only because `PieceColor` is a `String` raw-value enum whose cases
/// spell the old strings — which was an argument rather than a test until this file existed.
///
/// **The fixtures are hardcoded JSON on purpose.** Building them with the current
/// `JSONEncoder` would prove nothing: it would check today's encoder against today's
/// decoder and pass however far the on-disk format had drifted from what players have.
final class SavedGameCompatibilityTests: XCTestCase {

    /// White's pawn on f5 advancing to f6 — a legal one-move Glinski's game.
    ///
    /// HexPgn is a variant byte followed by two tile indices per move. Column `f` starts at
    /// offset 40, so f5 is 44 and f6 is 45. White's pawns open on b1, c2, d3 … f5, so this
    /// is a real move rather than an arbitrary pair of bytes.
    private static let oneMoveHexPgn: [UInt8] = [0, 44, 45]

    private var writtenFiles: [URL] = []

    override func tearDown() {
        for url in writtenFiles { try? FileManager.default.removeItem(at: url) }
        writtenFiles = []
        super.tearDown()
    }

    private func iso8601Decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// A save exactly as a shipped build writes it. `cpuColor` is a bare JSON string.
    private func shippedSaveJSON(cpuColor: String?) -> Data {
        let bytes = Self.oneMoveHexPgn.map(String.init).joined(separator: ",")
        let colorField = cpuColor.map { ",\"cpuColor\":\"\($0)\"" } ?? ""
        return Data("""
        {"date":"2025-06-14T12:34:56Z","hexPgn":[\(bytes)]\(colorField)}
        """.utf8)
    }

    // MARK: - Decoding

    func testSaveWrittenByAShippedVersionStillDecodes() throws {
        for color in ["black", "white"] {
            let save = try iso8601Decoder().decode(
                HexPgnSaveData.self,
                from: shippedSaveJSON(cpuColor: color)
            )
            XCTAssertEqual(save.hexPgn, Self.oneMoveHexPgn)
            XCTAssertEqual(
                save.cpuColor?.rawValue, color,
                "a bare \"\(color)\" string must still decode into PieceColor.\(color)"
            )
        }
    }

    /// Saves from before `cpuColor` was recorded simply lack the key.
    func testSavePredatingTheCpuColorKeyDecodesWithoutIt() throws {
        let save = try iso8601Decoder().decode(
            HexPgnSaveData.self,
            from: shippedSaveJSON(cpuColor: nil)
        )
        XCTAssertEqual(save.hexPgn, Self.oneMoveHexPgn)
        XCTAssertNil(save.cpuColor)
    }

    func testAnUnrecognisedCpuColorDoesNotCrashTheDecode() {
        // Guards the shape of the failure: a corrupt or future value should make the decode
        // throw, which the loader turns into "no saved game", rather than trap.
        XCTAssertThrowsError(
            try iso8601Decoder().decode(
                HexPgnSaveData.self,
                from: shippedSaveJSON(cpuColor: "purple")
            )
        )
    }

    // MARK: - Encoding (so the format cannot drift silently)

    /// The current encoder must still write what shipped builds can read.
    func testTodaysEncoderStillWritesTheShippedFormat() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(
            HexPgnSaveData(date: Date(), hexPgn: Self.oneMoveHexPgn, cpuColor: .black)
        )
        let object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["cpuColor"] as? String, "black", "cpuColor must stay a plain string")
        XCTAssertEqual(object["hexPgn"] as? [Int], Self.oneMoveHexPgn.map(Int.init))
        XCTAssertNotNil(object["date"] as? String, "date must stay an ISO-8601 string")
        XCTAssertEqual(
            Set(object.keys), ["date", "hexPgn", "cpuColor"],
            "an added or renamed key would not be readable by a shipped build"
        )
    }

    // MARK: - The real load path

    func testLoadingAShippedSaveFromDiskRebuildsTheBoard() throws {
        let filename = "compatibilityFixture-\(UUID().uuidString)"
        let url = getDocumentsDirectory().appendingPathComponent(filename)
        try shippedSaveJSON(cpuColor: "black").write(to: url)
        writtenFiles.append(url)

        let loaded = try XCTUnwrap(
            loadGameStateFromFile(from: filename),
            "a save written by a shipped build must load"
        )

        let from = try XCTUnwrap(Square(algebraic: "f5"))
        let to = try XCTUnwrap(Square(algebraic: "f6"))
        XCTAssertNil(loaded[from], "the pawn should have left f5")
        XCTAssertEqual(loaded[to]?.type, .pawn, "and arrived on f6")
        XCTAssertEqual(loaded[to]?.color, .white)
        XCTAssertEqual(loaded.cpuColor, .black)
        XCTAssertEqual(loaded.HexPgn, Self.oneMoveHexPgn)
    }

    /// A save predating `cpuColor` was always played against a Black CPU, and the loader
    /// still has to say so — otherwise resuming an old game flips the player's side.
    func testLoadingASavePredatingCpuColorDefaultsToABlackCPU() throws {
        let filename = "compatibilityFixture-\(UUID().uuidString)"
        let url = getDocumentsDirectory().appendingPathComponent(filename)
        try shippedSaveJSON(cpuColor: nil).write(to: url)
        writtenFiles.append(url)

        let loaded = try XCTUnwrap(loadGameStateFromFile(from: filename))
        XCTAssertEqual(loaded.cpuColor, .black)
    }

    func testGarbageOnDiskLoadsAsNoSavedGameRatherThanCrashing() throws {
        let filename = "compatibilityFixture-\(UUID().uuidString)"
        let url = getDocumentsDirectory().appendingPathComponent(filename)
        try Data("not json at all".utf8).write(to: url)
        writtenFiles.append(url)

        XCTAssertNil(loadGameStateFromFile(from: filename))
    }
}
