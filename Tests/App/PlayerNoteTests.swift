import HexChessCore
import SwiftUI
import XCTest
@testable import HexChess

/// The note at the right of a player's bar (`PlayerNote`) keeps its room whatever it says, so
/// nothing on the bar moves when a draw is offered or the game ends; and in the Mac's panel, which
/// is as wide as its bars, the board beside it does not move either (Sawyer, December 2026: the
/// board moved left at a resignation).
@MainActor
final class PlayerNoteTests: XCTestCase {
    private let resigned = PlayerNote.Kind.score("0", won: false, how: .resigned)
    private let drawAgreed = PlayerNote.Kind.score("½", won: false, how: .drawAgreed)
    /// What a bar may come to say online, besides its turn and check.
    private var online: [PlayerNote.Kind] { [resigned, .drawOffered, drawAgreed] }
    private let arrangements: [BoardPageArrangement] = [.stacked, .column, .panel, .narrowPanel]

    /// How wide `view` is, as `arrangement` draws it, when it may be as wide as it likes: what the
    /// bar is laid out by, and the Mac's panel too.
    private func idealWidth(_ view: some View, in arrangement: BoardPageArrangement) -> CGFloat {
        UIHostingController(rootView: view.fixedSize().environment(\.boardPageArrangement, arrangement))
            .sizeThatFits(in: CGSize(width: 2000, height: 2000)).width
    }

    /// How wide `note` is drawn when offered all the room it could want.
    private func drawnWidth(_ note: PlayerNote, in arrangement: BoardPageArrangement) -> CGFloat {
        UIHostingController(rootView: note.environment(\.boardPageArrangement, arrangement))
            .sizeThatFits(in: CGSize(width: 2000, height: 200)).width
    }

    /// A bar with a name too long for most bars, which is when the note's width matters.
    private func bar(saying note: PlayerNote.Kind) -> PlayerBar {
        PlayerBar(
            seat: GameSeat(side: .white, name: "Bartholomew Featherstonehaugh", rating: 1000),
            variant: .glinski, taken: [], lead: nil, note: note, turnNote: .yourTurn,
            laterNotes: online, boardEdge: .top)
    }

    func testABarIsAsWideWhateverItsNoteSays() {
        for arrangement in arrangements {
            let duringTheGame = idealWidth(bar(saying: .yourTurn), in: arrangement)
            for note in [PlayerNote.Kind.none, .check, .left, .drawOffered, resigned, drawAgreed] {
                XCTAssertEqual(
                    idealWidth(bar(saying: note), in: arrangement), duringTheGame, accuracy: 0.5,
                    "\(note) in \(arrangement)")
            }
        }
    }

    func testTheMacsPanelKeepsRoomForEverythingTheGameMaySay() {
        let room = idealWidth(PlayerNote(kind: .yourTurn, turn: .yourTurn, later: online), in: .panel)
        for note in online {
            XCTAssertLessThanOrEqual(
                drawnWidth(PlayerNote(kind: note, turn: .yourTurn), in: .panel), room + 0.5, "\(note)")
        }
        XCTAssertGreaterThan(
            room, idealWidth(PlayerNote(kind: .yourTurn, turn: .yourTurn), in: .panel) + 1,
            "the end's note is wider than the turn's, or this test proves nothing")
    }

    /// Kept elsewhere, the room would cut most names short in many languages: there a wider note
    /// takes what the name leaves, and says less where that is too little.
    func testElsewhereTheRoomIsKeptOnlyForTheTurnAndCheck() {
        for arrangement in [BoardPageArrangement.stacked, .column, .narrowPanel] {
            XCTAssertEqual(
                idealWidth(PlayerNote(kind: .yourTurn, turn: .yourTurn, later: online), in: arrangement),
                idealWidth(PlayerNote(kind: .yourTurn, turn: .yourTurn), in: arrangement), accuracy: 0.5,
                "\(arrangement)")
        }
    }
}
