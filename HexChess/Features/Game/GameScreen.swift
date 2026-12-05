import HexChessCore
import HexChessUI
import SwiftUI

/// A game on the 2.0 board, for the modes played on this device.
///
/// The game begins when the screen appears, not when the menu builds the link to it, so that
/// opening the menu never reads or deletes a saved game.
struct GameScreen: View {
    let setup: GameSetup
    @Environment(\.gameServices) private var services

    @State private var controller: GameController?
    @State private var showsResult = false
    @Environment(\.dismiss) private var dismiss

    static let background = Color(red: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255)

    var body: some View {
        ZStack {
            Self.background.ignoresSafeArea()
            if let controller {
                GameTable(controller: controller, match: setup.match, nearby: setup.nearbyMatch)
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
        let controller = setup.makeController(services: services)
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

    /// Online and nearby, there is no rematch, and online the change to the player's rating appears
    /// once the server has it.
    private func result(_ outcome: Outcome, of controller: GameController) -> some View {
        let variant = controller.game.variant
        return GameOverWindow(
            winner: outcome.winnerName(in: variant) ?? "", method: outcome.methodName,
            isDraw: variant.winner(of: outcome) == nil,
            isOnlineMultiplayer: setup.match != nil || setup.nearbyMatch != nil,
            eloText: setup.match?.rating.text ?? "",
            completion: { action in
                if action == "rematch" { controller.rematch() }
            },
            onClose: { showsResult = false }
        )
        .customLabelButtonStyle()
        .transition(.opacity)
    }
}

extension GameSetup {
    /// The online game, if this is one.
    var match: OnlineMatch? {
        if case .online(let match) = self { match } else { nil }
    }

    /// The game with someone nearby, if this is one.
    var nearbyMatch: NearbyMatch? {
        if case .nearby(let match) = self { match } else { nil }
    }
}

extension Outcome {
    /// For example "White wins by Checkmate!", by the scoring of `variant`.
    func resultText(in variant: Variant) -> String {
        GameOverWindow.resultText(
            winner: winnerName(in: variant) ?? "", method: methodName, isDraw: variant.winner(of: self) == nil)
    }
}
