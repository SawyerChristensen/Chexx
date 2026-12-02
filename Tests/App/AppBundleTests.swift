import XCTest

/// What the built app carries inside it, checked on the app these tests run in.
///
/// The iMessage app and the Live Activity are extensions that ship inside `HexChess.app`. An
/// Xcode platform filter decides whether they are copied in. From September to December 2026 it
/// read `ipados` alone, which on an iPhone build means never: both extensions were missing from
/// every iPhone build, every simulator build and these tests, and nothing noticed until the
/// iMessage app would not appear in Messages. The filter must name `ios`.
final class AppBundleTests: XCTestCase {

    func testTheAppCarriesTheIMessageAppAndTheLiveActivity() throws {
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL, "the app has no PlugIns folder")
        let carried = (try? FileManager.default.contentsOfDirectory(atPath: plugIns.path)) ?? []

        XCTAssert(carried.contains("HexChessMessages.appex"), "no iMessage app, only \(carried)")
        XCTAssert(carried.contains("HexChessWidgets.appex"), "no Live Activity, only \(carried)")
    }
}
