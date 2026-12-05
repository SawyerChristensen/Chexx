import HexChessCore
import HexChessUI
import SwiftUI

/// A game, drawn as the Puzzles tab is: the board on the home screen's background, the way back at
/// the top left and the settings at the top right. The board and what goes with it are a
/// `BoardPage` (`GameTable`).
///
/// The top bar is the tabs' own (`HomeTopBar`), the chevron where the Play tab's stands (on the Mac
/// in the window's toolbar, whose title is taken out), and the moves so far run across the page
/// between it and whose move it is (`GameTable`).
///
/// It is pushed over the menu and covers the tabs, so that it is never left running behind another:
/// on iPhone and iPad it hides the tab bar, and on the Mac, whose tabs are in the window's toolbar,
/// the window's stack holds the whole tab view (`HomeView`).
///
/// The game begins when the screen appears, not when the menu builds the link to it, so that
/// opening the menu never reads or deletes a saved game.
struct GameScreen: View {
    let setup: GameSetup
    @Environment(\.gameServices) private var services

    @State private var controller: GameController?
    @State private var showsResult = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                HomeTopBar(hasTabBar: false, leadingButtons: { backButton })
                if let controller {
                    GameTable(controller: controller, match: setup.match, nearby: setup.nearbyMatch)
                        .onChange(of: controller.game.outcome) { showsResult = controller.game.outcome != nil }
                } else {
                    Spacer(minLength: 0)
                }
            }
            if showsResult, let controller, let outcome = controller.game.outcome {
                result(outcome, of: controller)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { MenuBackground().ignoresSafeArea() }
        // Hides the system's back button and its swipe, so a game is only left on purpose.
        .navigationBarBackButtonHidden(true)
        #if os(macOS)
        .withoutWindowTitle()
        #else
        .toolbar(.hidden, for: .tabBar)
        #endif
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

    /// The Play tab's chevron, in its place (`MenuCornerButton`).
    private var backButton: some View {
        Button { dismiss() } label: {
            TopBarIcon(systemName: "chevron.backward")
        }
        .crossPlatformHoverEffect()
        .accessibilityLabel("Back")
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

#if os(macOS)
private extension View {
    /// No title in the window's toolbar, where the home screen has its tabs.
    @ViewBuilder
    func withoutWindowTitle() -> some View {
        if #available(macOS 15, *) {
            toolbar(removing: .title)
        } else {
            self
        }
    }
}
#endif
