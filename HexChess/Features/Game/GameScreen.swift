import HexChessCore
import HexChessUI
import SwiftUI

/// A game on the 2.0 board, for the modes played on this device.
///
/// The game begins when the screen appears, not when the menu builds the link to it, so that
/// opening the menu never reads or deletes a saved game.
struct GameScreen: View {
    let setup: GameSetup

    @State private var controller: GameController?
    @State private var showsResult = false
    @Environment(\.dismiss) private var dismiss

    static let background = Color(red: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255)

    var body: some View {
        ZStack {
            Self.background.ignoresSafeArea()
            if let controller {
                GameTable(controller: controller)
                    .onChange(of: controller.game.outcome) { showsResult = controller.game.outcome != nil }
                if showsResult, let outcome = controller.game.outcome {
                    result(outcome, of: controller)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .platformLeading) { backButton }
        }
        .onAppear(perform: begin)
        .onDisappear { controller?.stop() }
    }

    private func begin() {
        guard controller == nil else { return }
        let controller = setup.makeController()
        self.controller = controller
        showsResult = controller.game.outcome != nil
        controller.start()
    }

    /// Hides the system's back button and its swipe, so a game is only left on purpose.
    private var backButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.backward")
                .foregroundColor(.white)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Game.back)
    }

    private func result(_ outcome: Outcome, of controller: GameController) -> some View {
        GameOverWindow(
            winner: outcome.winnerName ?? "", method: outcome.methodName, isDraw: outcome.winner == nil,
            isOnlineMultiplayer: false, eloText: "",
            completion: { action in
                if action == "rematch" { controller.rematch() }
            },
            onClose: { showsResult = false }
        )
        .customLabelButtonStyle()
        .transition(.opacity)
    }
}

extension Outcome {
    /// The winner as the string catalog names a side, or nil for a draw.
    var winnerName: String? {
        winner.map { $0 == .white ? "white" : "black" }
    }

    /// How the game ended, as the string catalog names it.
    var methodName: String {
        switch self {
        case .checkmate: "Checkmate"
        case .stalemate: "Stalemate"
        case .quietMoveLimit: "Fifty-Move Rule"
        case .repetition: "Threefold Repetition"
        }
    }

    /// For example "White wins by Checkmate!".
    var resultText: String {
        GameOverWindow.resultText(winner: winnerName ?? "", method: methodName, isDraw: winner == nil)
    }
}
