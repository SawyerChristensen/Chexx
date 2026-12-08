import HexChessCore
import HexChessUI
import SwiftUI

/// Part 3's board: a game from the starting position, for the reader to play both sides of and
/// see how one goes (Sawyer, December 2026). Either side's pieces are picked up on its turn, as in
/// Pass & Play, but the board never turns: White stays at the foot, as on the pieces' boards
/// before it. Its dots, its last move's tint and its motion follow Settings, as a game's do. Only
/// the pieces that may move take a touch until one is picked up (`passesIdleTouches`): a swipe
/// that starts anywhere else on the board scrolls the column or turns the page, as on the pieces'
/// boards.
///
/// It is the page's alone: nothing is saved, earned, counted or played aloud, and the Learn tab
/// makes it again, from the start, once its page has left the screen (`pageVisit`).
struct PracticeBoard: View {
    @State private var game = Game(.glinski)

    @AppStorage(.highlightEnabled) private var highlightEnabled: Bool
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool

    var body: some View {
        BoardView(
            game: game, orientation: .white, movable: [.white, .black],
            showsLegalMoves: highlightEnabled, lowMotion: lowMotionEnabled, passesIdleTouches: true
        ) { move in
            guard let next = try? game.playing(move).game else { return }
            game = next
        }
    }
}
