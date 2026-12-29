import SwiftUI
import XCTest
import HexChessUI
@testable import HexChess

/// Settings ▸ Theme as it is stored: under `SharedSetting.theme`, by the theme's id, beige until one
/// is chosen, and read the same way by Settings, the views (`themed()`) and the Live Activity.
@MainActor
final class ThemeChoiceTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "ThemeChoiceTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    /// As `SettingsView` and `themed()` declare it, in the defaults the app shares with its
    /// iMessage app.
    private func storage() -> AppStorage<AppTheme> {
        AppStorage(.theme, store: defaults)
    }

    /// A player who never opens Settings sees the board as it always was.
    func testNothingChosenIsBeige() {
        XCTAssertEqual(storage().wrappedValue, .beige)
        XCTAssertEqual(AppTheme.chosen(in: defaults), .beige)
    }

    func testAChoiceIsStoredByItsIdAndReadBack() {
        storage().wrappedValue = .green

        XCTAssertEqual(defaults.string(forKey: "theme"), "green")
        XCTAssertEqual(storage().wrappedValue, .green, "read again, as after a relaunch")
        XCTAssertEqual(AppTheme.chosen(in: defaults), .green, "what the Live Activity is started in")
    }

    /// A theme a later version added, or a mistyped value, is not a crash or a blank board.
    func testAnIdThisVersionDoesNotKnowIsBeige() {
        defaults.set("walnut", forKey: SharedSetting.theme.name)

        XCTAssertEqual(storage().wrappedValue, .beige)
        XCTAssertEqual(AppTheme.chosen(in: defaults), .beige)
    }

    /// With the system's Increase Contrast on, the accent darkens in light mode, so that white words
    /// read on it; in dark mode, where the page's black is on it already, it stays. Off, it is the
    /// theme's own in both.
    func testTheAccentDarkensWithIncreasedContrast() throws {
        func accent(_ theme: AppTheme, _ style: UIUserInterfaceStyle, _ contrast: UIAccessibilityContrast) -> UIColor {
            UIColor(theme.accent).resolvedColor(with: UITraitCollection {
                $0.userInterfaceStyle = style
                $0.accessibilityContrast = contrast
            })
        }
        for theme in AppTheme.allCases {
            let usual = accent(theme, .light, .normal)
            XCTAssertEqual(accent(theme, .dark, .normal), usual, theme.rawValue)
            XCTAssertEqual(accent(theme, .dark, .high), usual, theme.rawValue)
            let increased = accent(theme, .light, .high)
            XCTAssertGreaterThanOrEqual(try contrastWithWhite(increased), 4.5, theme.rawValue)
            XCTAssertLessThan(try contrastWithWhite(usual), 4.5, theme.rawValue)
        }
    }

    /// WCAG's contrast ratio of a colour with white.
    private func contrastWithWhite(_ color: UIColor) throws -> Double {
        let parts = try XCTUnwrap(color.cgColor.converted(
            to: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), intent: .defaultIntent, options: nil)?.components)
        let linear = parts.prefix(3).map { Double($0) }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 1.05 / (0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05)
    }

    /// UI tests start from a clean slate by removing every `SharedSetting`, the theme included.
    func testTheUITestsResetForgetsIt() {
        XCTAssertTrue(SharedSetting.allCases.contains(.theme))
    }

    /// A 1.x player's settings, and a theme chosen in 2.0 before the iMessage app shared it, were
    /// in the app's own defaults: the first launch brings them over.
    func testWhatTheAppKeptIsBroughtOverOnce() {
        let old = UserDefaults(suiteName: suite + ".old")!
        defer { UserDefaults().removePersistentDomain(forName: suite + ".old") }
        old.set("blue", forKey: "theme")
        old.set(false, forKey: "highlightEnabled")

        SharedSetting.bringOver(from: old, to: defaults)

        XCTAssertEqual(AppTheme.chosen(in: defaults), .blue)
        XCTAssertFalse(defaults.isOn(.highlightEnabled))
        XCTAssertTrue(defaults.isOn(.soundEffectsEnabled), "never set: as the switch shows it")

        // Chosen since in the iMessage app: the next launch leaves it alone.
        defaults.set("green", forKey: "theme")
        SharedSetting.bringOver(from: old, to: defaults)
        XCTAssertEqual(AppTheme.chosen(in: defaults), .green)
    }
}
