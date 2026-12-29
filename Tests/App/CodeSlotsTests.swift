import XCTest
@testable import HexChess

/// A code typed on Join's page (`CodeSlots`): what of it counts, and what a backspace takes.
@MainActor
final class CodeSlotsTests: XCTestCase {
    func testOnlyLettersCountAsCapitalsAndNoMoreThanSix() {
        XCTAssertEqual(CodeSlots.cleaned("a1b2c3d4e5f6"), "ABCDEF")
        XCTAssertEqual(CodeSlots.cleaned(" ab-cé/"), "ABC")
        XCTAssertEqual(CodeSlots.cleaned("abcdefgh"), "ABCDEF")
        XCTAssertEqual(CodeSlots.cleaned("123"), "")
    }

    /// A backspace that takes a letter off the slots is left alone: writing to the field while it
    /// is typed into drops the keys that land meanwhile.
    func testABackspaceThatTakesALetterIsLeftAlone() {
        XCTAssertNil(CodeSlots.backspaced(from: "abc", to: "ab"))
        XCTAssertNil(CodeSlots.backspaced(from: "a1b", to: "a1"))
        XCTAssertNil(CodeSlots.backspaced(from: "abc", to: ""))
    }

    func testABackspaceOnWhatNoSlotShowsTakesTheLastLetterShown() {
        XCTAssertEqual(CodeSlots.backspaced(from: "abc1", to: "abc"), "AB")
        XCTAssertEqual(CodeSlots.backspaced(from: "abc12", to: "abc1"), "AB")
        XCTAssertEqual(CodeSlots.backspaced(from: "abcdefgh", to: "abcdefg"), "ABCDE")
        XCTAssertEqual(CodeSlots.backspaced(from: "12", to: "1"), "")
    }

    func testTypingIsNeverABackspace() {
        XCTAssertNil(CodeSlots.backspaced(from: "", to: "1"))
        XCTAssertNil(CodeSlots.backspaced(from: "abc", to: "abc1"))
        XCTAssertNil(CodeSlots.backspaced(from: "abc", to: "xy"))
    }
}
