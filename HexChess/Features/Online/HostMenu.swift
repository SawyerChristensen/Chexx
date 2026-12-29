import HexChessUI
import SwiftUI

/// Host's page, as Pocket Poker's Host turns its bars over: the Online page's buttons become Get
/// Game Code and iMessage Game where they stand, with the page's Back between them in the row where
/// it has one (`MenuBackButton`).
///
/// Get Game Code makes a game on the server, a spinner in its words' place at once, on the button's
/// own shape. The game's code then takes the page's title, in Host's place (`MenuTitle`), and the
/// button turns into Share Code, which shares it in words and as a link (`GameLink`). The maker
/// plays Black (`OnlineLobby.create`). Once there is a code, iMessage Game gives way to Start, which
/// opens the board to wait there; the board opens by itself the moment a friend joins. iMessage
/// Game sends the game into a conversation instead, to be played in the iMessage app
/// (`MessagesInvite`). There is no iMessage on a Mac, or without Messages: there, with no Back
/// either, Get Game Code stands alone in the middle, and Start comes in under it (Sawyer, December
/// 2026: an empty row held it up). Leaving the page throws away a code nobody used.
struct HostMenu: View {
    /// The code of the game made here, which the title shows (`PlayTab`); nil until there is one.
    @Binding var code: String?
    /// Back to the Online page.
    let back: () -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    @Environment(OnlineLobby.self) private var lobby

    @State private var match: OnlineMatch?
    @State private var isMaking = false
    /// The board was opened for the game made here, which is then the game's to end. The page
    /// is made anew when the game is left, Get Game Code new again.
    @State private var started = false
    @State private var showsMessages = false
    @State private var error: String?

    @Environment(\.menuHasPageBack) private var hasPageBack

    var body: some View {
        MenuButtonStack {
            codeButton
                .morphs(as: .featured)

            if hasPageBack || match != nil || MessagesInvite.isAvailable {
                pair
            }
        }
        .onlineErrorAlert($error)
        .sheet(isPresented: $showsMessages) {
            MessagesInvite { _ in showsMessages = false }
                .ignoresSafeArea()
        }
        // A friend typed the code in: to the board.
        .onChange(of: match?.opponentID) {
            if match?.opponentID != nil, !started { start() }
        }
        // Into the title. A page made anew, after a game, clears the last one's code.
        .onChange(of: match?.code, initial: true) { _, made in
            code = made
            // What the title now shows. The letters apart, so that they are read as a code.
            if let made { Speech.say("\(String(localized: "Game Code")): \(CodeSlots.spoken(made))") }
        }
        // Back, or another tab: a game nobody has joined is deleted, as when its board is left, so
        // nobody can join it later, and Get Game Code is new again for when the page is back.
        .onDisappear {
            guard let match, !started else { return }
            lobby.discard(match)
            self.match = nil
            code = nil
        }
    }

    /// The row under Get Game Code: the page's Back where it has one, and iMessage Game, or Start
    /// once there is a code.
    private var pair: some View {
        MenuPair {
            MenuBackButton(action: back)
            if match != nil {
                Button(action: start) {
                    MenuButtonLabel("Start", trailingImage: "arrow.forward", size: .regular, style: .outlined)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Online.start)
                .morphs(as: .trailing)
                .transition(.menuWordsReplace)
            } else if MessagesInvite.isAvailable {
                Button { showsMessages = true } label: {
                    MenuButtonLabel("iMessage Game", size: .regular, style: .outlined)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Online.messages)
                .morphs(as: .trailing)
                .transition(.menuWordsReplace)
            }
        }
    }

    // MARK: - Get Game Code

    /// Get Game Code, a spinner in its words' place while the server makes the game, then Share
    /// Code, the game's code being in the title.
    @ViewBuilder
    private var codeButton: some View {
        if let match {
            // The code in words, and the link that opens the game in the app (`GameLink`).
            ShareLink(item: GameLink.url(for: match.code), message: Text(Self.invitation(to: match.code))) {
                MenuButtonLabel("Share Code", systemImage: "square.and.arrow.up")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Online.shareCode)
            .transition(.menuWordsReplace)
        } else {
            Button(action: make) {
                MenuButtonLabel("Get Game Code", isWaiting: isMaking)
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
        guard let match else { return }
        started = true
        play(.online(match))
    }
}
