import HexChessUI
import SwiftUI

/// Host's page, as Pocket Poker's Host turns its bars over: the Online page's buttons become Game
/// Code, Back and iMessage where they stand.
///
/// Game Code makes a game on the server and becomes its code, a letter to a slot, which a press
/// then shares. The maker plays Black (`OnlineLobby.create`). Once there is a code, iMessage gives
/// way to Start, which opens the board to wait there; the board opens by itself the moment a friend
/// joins. iMessage sends the game into a conversation instead, to be played in the iMessage app
/// (`MessagesInvite`); there is no iMessage on a Mac, or without Messages, so Back stands alone.
/// Leaving the page throws away a code nobody used.
struct HostMenu: View {
    /// Back to the Online page.
    let back: () -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby
    @Environment(\.menuScale) private var scale

    @State private var match: OnlineMatch?
    @State private var isMaking = false
    /// The board was opened for the game made here, which is then the game screen's to end.
    @State private var started = false
    @State private var showsGame = false
    @State private var showsMessages = false
    @State private var error: String?

    var body: some View {
        MenuButtonStack {
            codeButton
                .morphs(as: .featured)

            MenuPair {
                MenuBackButton(action: back)
                if match != nil {
                    Button(action: start) {
                        MenuButtonLabel("Start", size: .regular, style: .outlined)
                    }
                    .crossPlatformHoverEffect()
                    .accessibilityIdentifier(A11y.Online.start)
                    .morphs(as: .trailing)
                    .transition(.menuWordsReplace)
                } else if MessagesInvite.isAvailable {
                    Button { showsMessages = true } label: {
                        MenuButtonLabel("iMessage", size: .regular, style: .outlined)
                    }
                    .crossPlatformHoverEffect()
                    .accessibilityIdentifier(A11y.Online.messages)
                    .morphs(as: .trailing)
                    .transition(.menuWordsReplace)
                }
            }
        }
        .onlineErrorAlert($error)
        .sheet(isPresented: $showsMessages) {
            MessagesInvite { _ in showsMessages = false }
                .ignoresSafeArea()
        }
        .navigationDestination(isPresented: $showsGame) {
            if let match { OnlineGameScreen(match: match, onPlay: onPlay) }
        }
        // A friend typed the code in: to the board.
        .onChange(of: match?.opponentID) {
            if match?.opponentID != nil, !started { start() }
        }
        // Back from the board: the game was the game screen's to end, and Game Code is new again.
        .onChange(of: showsGame) {
            if !showsGame, started {
                match = nil
                started = false
            }
        }
        // Back, or another tab: a game nobody has joined is deleted, as when its board is left, so
        // nobody can join it later.
        .onDisappear {
            if let match, !started { lobby.discard(match) }
        }
    }

    // MARK: - Game Code

    /// Game Code, a spinner while the server makes the game, then the game's code, which shares it.
    @ViewBuilder
    private var codeButton: some View {
        if let match {
            ShareLink(item: Self.invitation(to: match.code)) {
                HStack(spacing: 14 * scale) {
                    CodeSlots(code: match.code)
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 22 * scale, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .menuButtonFace(.filled)
            }
            .crossPlatformHoverEffect()
            .accessibilityLabel(Text(verbatim: match.code))
            .accessibilityHint(Text("Shares the code"))
            .accessibilityIdentifier(A11y.Online.code)
            .transition(.menuWordsReplace)
        } else {
            Button(action: make) {
                ZStack {
                    // Kept underneath, so the button keeps its size.
                    MenuButtonLabel("Game Code")
                        .opacity(isMaking ? 0 : 1)
                    if isMaking { MenuButtonSpinner() }
                }
            }
            .crossPlatformHoverEffect()
            .disabled(isMaking)
            .accessibilityIdentifier(A11y.Online.gameCode)
            .transition(.menuWordsReplace)
        }
    }

    /// What the code is shared as.
    static func invitation(to code: String) -> String {
        String(localized: "Play Hex Chess with me! Press Online, then Join, and enter the code \(code).")
    }

    private func make() {
        guard !isMaking else { return }
        isMaking = true
        Task {
            do {
                let made = try await lobby.create()
                // Listening from now, to know when a friend joins.
                made.begin()
                withAnimation(.snappy) { match = made }
            } catch {
                self.error = error.onlineMessage(otherwise: "Failed to create a game.")
            }
            isMaking = false
        }
    }

    private func start() {
        started = true
        showsGame = true
    }
}
