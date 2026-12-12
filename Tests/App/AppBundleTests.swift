import AVFoundation
import HexChessCore
import HexChessUI
import UIKit
import XCTest
@testable import HexChess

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

    /// A notification's own sound must be at the top of the app, as audio iOS plays for one:
    /// uncompressed, IMA4, µ-law or a-law, under 30 seconds. One it cannot find or play sounds as
    /// the phone's own, and nothing else notices; the server names a move's and a resignation's
    /// (`Backend/cloudflare/src/push/push.ts`).
    func testTheAppCarriesEveryNotificationSoundInAFormItPlays() throws {
        let playable = [kAudioFormatLinearPCM, kAudioFormatAppleIMA4, kAudioFormatULaw, kAudioFormatALaw]
        for sound in NotificationManager.Sound.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: sound.rawValue, withExtension: nil), "no \(sound.rawValue)")
            let file = try AVAudioFile(forReading: url)
            XCTAssert(playable.contains(file.fileFormat.streamDescription.pointee.mFormatID), sound.rawValue)
            XCTAssertLessThan(Double(file.length) / file.fileFormat.sampleRate, 30, sound.rawValue)
        }
    }

    /// `docs/GameCenterResources.gamekit` is Xcode's Game Center document: a badge for every
    /// achievement in every language and their list, 80 MB, for Xcode's eyes only. It was once in
    /// the app's synchronized folder, kept out of the app by an exception that held only while the
    /// project listed it under `explicitFolders`. Xcode dropped that line when it saved the project,
    /// and the xcodeproj gem later did too (December 2026): the files then joined the app one by
    /// one, loose at its top, and a Release build for the iPhone grew from 38 MB to 121. The App
    /// Store thins pictures in an asset catalogue for each device, but not loose files. It now
    /// lives outside every target's folder; nothing else would notice it coming back.
    func testTheAppCarriesNoGameCenterDocument() throws {
        let app = Bundle.main.bundleURL
        let walker = try XCTUnwrap(FileManager.default.enumerator(atPath: app.path))
        let strays = walker.compactMap { $0 as? String }.filter { path in
            let name = (path as NSString).lastPathComponent
            return name.hasPrefix("AchievementImage-") || name == "gameCenterResources.json"
                || name.hasSuffix(".gamekit")
        }
        XCTAssert(strays.isEmpty, "\(strays.count) Game Center files in the app, such as \(strays.prefix(3))")
    }

    /// The launch screen is the launch grid (`UILaunchScreen` in `Info.plist`), which the launch
    /// animation starts from (`LaunchCurtain`). From September to December 2026 the setting that
    /// named 1.x's launch storyboard was gone, and no build had a launch screen; nothing noticed.
    @MainActor
    func testTheLaunchScreenIsTheLaunchGridCoveringTheScreen() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertNil(info["UILaunchStoryboardName"], "a launch storyboard is named, and would win")
        let launch = try XCTUnwrap(info["UILaunchScreen"] as? [String: Any], "no launch screen")
        XCTAssertEqual(launch["UIImageName"] as? String, "LaunchGrid")

        let picture = try XCTUnwrap(UIImage(named: "LaunchGrid"), "no launch picture")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let screen = scene.screen.bounds.size
        // iOS shows the picture at its own size, centred, and never scales it.
        XCTAssertGreaterThanOrEqual(picture.size.width, screen.width)
        XCTAssertGreaterThanOrEqual(picture.size.height, screen.height)
    }

    /// The pieces are drawn from HexChessUI's bundle too. Until phase 9 the app and the iMessage
    /// app also carried a copy of the same pictures for the 1.x boards, which nothing read.
    func testTheAppAndTheIMessageAppCarryEveryPiecePicture() throws {
        let app = Bundle.main.bundleURL
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let names = Set(Variant.all.flatMap(\.pieces).map(\.name))
        for host in [app, plugIns.appending(path: "HexChessMessages.appex")] {
            let bundle = try XCTUnwrap(Bundle(url: host.appending(path: "HexChessKit_HexChessUI.bundle")))
            for side in ["white", "black"] {
                for name in names {
                    XCTAssertNotNil(
                        UIImage(named: "\(side)_\(name)", in: bundle, with: nil),
                        "\(host.lastPathComponent) has no \(side)_\(name)")
                }
            }
        }
    }
}
