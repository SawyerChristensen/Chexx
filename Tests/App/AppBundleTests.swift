import XCTest
import HexChessUI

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

    /// The sounds come from HexChessUI's own bundle, which Xcode copies into the app and into the
    /// iMessage app. When the sounds moved there (phase 7) an incremental build kept the old,
    /// soundless copy of that bundle: the game was silent and nothing else failed.
    func testTheAppAndTheIMessageAppCarryEverySound() throws {
        let app = Bundle.main.bundleURL
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        for host in [app, plugIns.appending(path: "HexChessMessages.appex")] {
            let bundle = host.appending(path: "HexChessKit_HexChessUI.bundle")
            let files = (try? FileManager.default.contentsOfDirectory(atPath: bundle.path)) ?? []
            let names = Set(files.map { ($0 as NSString).deletingPathExtension })
            for sound in SoundEffects.Sound.allCases {
                XCTAssert(names.contains(sound.rawValue), "\(host.lastPathComponent) has no \(sound.rawValue)")
            }
        }
    }
}
