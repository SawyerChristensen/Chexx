import HexChessCore
import HexChessUI
import SwiftUI

extension View {
    /// VoiceOver says what comes about in a game besides its moves, which the board says itself
    /// (`BoardView`), and its end, which the card over it says (`GameOverCard`): who is playing as
    /// it opens, and then someone taking the empty seat, a draw offered, a partner nearby gone. A
    /// sighted player sees each in the bars.
    func saysGameNews(_ controller: GameController, seats: GameSeats, nearby: NearbyMatch?) -> some View {
        modifier(GameNews(controller: controller, seats: seats, nearby: nearby))
    }
}

private struct GameNews: ViewModifier {
    let controller: GameController
    let seats: GameSeats
    let nearby: NearbyMatch?

    func body(content: Content) -> some View {
        content
            .task {
                // Once VoiceOver has gone from the menu's button, now away, to something here.
                do { try await Task.sleep(for: voiceOverSettling) } catch { return }
                Speech.say(Speech.sentences(opponent, turn), .queued)
            }
            .onChange(of: opponent) { Speech.say(Speech.sentences(opponent, turn), .urgent) }
            .onChange(of: controller.drawOffer) {
                if controller.drawOffer == .theirs { Speech.say(String(localized: "Draw offered"), .urgent) }
            }
            .onChange(of: nearby?.opponentLeft) {
                if nearby?.opponentLeft == true { Speech.say(String(localized: "Your opponent left"), .urgent) }
            }
    }

    /// "Medium, Black": who plays against the one person here, and which side. Nil where two people
    /// share the device, or nobody here plays.
    private var opponent: String? {
        let here = controller.mode.players.localSides
        guard here.count == 1, let side = here.first?.opponent else { return nil }
        return "\(seats[side].name), \(GameSeats.name(of: side))"
    }

    /// Whose move it is, while the game goes on.
    private var turn: String? {
        let game = controller.game
        guard game.outcome == nil else { return nil }
        if controller.mode.players.localSides == [game.sideToMove] { return String(localized: "Your turn") }
        return game.sideToMove == .white
            ? String(localized: "White to move") : String(localized: "Black to move")
    }
}
