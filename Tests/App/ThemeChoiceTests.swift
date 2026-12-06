import SwiftUI
import XCTest
import HexChessUI
@testable import HexChess

/// Settings ▸ Theme as it is stored: under `SettingsKey.theme`, by the theme's id, beige until one
/// is chosen, and read the same way by Settings, the views (`ChosenTheme`) and the Live Activity.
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

    /// As `SettingsView` and `ChosenTheme` declare it.
    private func storage() -> AppStorage<AppTheme> {
        AppStorage(wrappedValue: .beige, SettingsKey.theme.name, store: defaults)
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
        defaults.set("walnut", forKey: SettingsKey.theme.name)

        XCTAssertEqual(storage().wrappedValue, .beige)
        XCTAssertEqual(AppTheme.chosen(in: defaults), .beige)
    }

    /// UI tests start from a clean slate by removing every `SettingsKey`, the theme included.
    func testTheUITestsResetForgetsIt() {
        XCTAssertTrue(SettingsKey.allCases.contains(.theme))
    }
}
