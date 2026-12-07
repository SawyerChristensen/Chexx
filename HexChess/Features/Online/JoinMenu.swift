import HexChessUI
import SwiftUI

/// Join's page, as Pocket Poker's Join turns its bars over: the Online page's buttons become Enter
/// Code and Bluetooth where they stand, with the page's Back between them in the row where it has
/// one (`MenuBackButton`).
///
/// Enter Code turns into the code's slots, with the keyboard up, and Bluetooth into Join, which
/// takes the game the code names; Back puts the code away again. Bluetooth looks for someone nearby
/// who pressed it too, with no code or internet (`NearbyMatch`), and says so on the featured
/// button meanwhile; Back stops looking. Either way the board opens as soon as there is a game.
/// An invite link opened (`GameLink`) types its code in and joins, as if the player had.
struct JoinMenu: View {
    /// What the page is doing. `PlayTab` holds it, since Back first returns to `choosing`.
    enum Stage {
        /// Enter Code or Bluetooth.
        case choosing
        case typing
        case searching
    }

    @Binding var stage: Stage
    /// One page back, which first puts away a code or a search (`PlayTab`).
    let back: () -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    @Environment(OnlineLobby.self) private var lobby
    @Environment(NearbyLobby.self) private var nearby
    @EnvironmentObject private var quickActions: QuickActionManager

    /// As typed, of any case; `code` is what of it counts.
    @State private var typed = ""
    @State private var isJoining = false
    @FocusState private var isTyping: Bool
    @State private var nearbyMatch: NearbyMatch?
    /// A game was found and is on the board, the game's to end from now on. The page is made anew
    /// when the game is left, Enter Code and Bluetooth again.
    @State private var started = false
    @State private var error: String?

    private var code: String { CodeSlots.cleaned(typed) }

    var body: some View {
        MenuButtonStack {
            featured
                .morphs(as: .featured)

            MenuPair {
                MenuBackButton(action: back)
                trailing
            }
        }
        .background { codeField }
        .onlineErrorAlert($error)
        // Someone nearby pressed Bluetooth too.
        .onChange(of: nearbyMatch?.isPaired) {
            if let nearbyMatch, nearbyMatch.isPaired { start(.nearby(nearbyMatch)) }
        }
        // Back, with a code being typed or someone being looked for; never the game's own.
        .onChange(of: stage) {
            if stage == .choosing, !started { reset() }
        }
        // Another tab was opened while looking.
        .onDisappear {
            if !started { nearbyMatch?.leave() }
        }
        .onChange(of: quickActions.pendingInvite, initial: true, acceptInvite)
    }

    // MARK: - The buttons

    @ViewBuilder
    private var featured: some View {
        switch stage {
        case .choosing:
            Button(action: enterCode) {
                MenuButtonLabel("Enter Code")
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Online.enterCode)
            .transition(.menuWordsReplace)
        case .typing:
            // Pressed, it brings the keyboard back.
            Button { isTyping = true } label: {
                ZStack {
                    CodeSlots(code: code)
                        .opacity(isJoining ? 0 : 1)
                    if isJoining { MenuButtonSpinner() }
                }
                .menuButtonFace(.filled)
            }
            .crossPlatformHoverEffect()
            .accessibilityLabel(Text("Enter Code"))
            .accessibilityValue(Text(verbatim: code))
            .accessibilityIdentifier(A11y.Online.codeSlots)
            .transition(.menuWordsReplace)
        case .searching:
            NearbyStatus(match: nearbyMatch)
                .transition(.menuWordsReplace)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch stage {
        case .choosing:
            Button(action: search) {
                MenuButtonLabel("Bluetooth", size: .regular, style: .outlined)
            }
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Online.bluetooth)
            .morphs(as: .trailing)
            .transition(.menuWordsReplace)
        case .typing:
            Button(action: join) {
                MenuButtonLabel("Join", systemImage: "checkmark", size: .regular, style: .outlined)
            }
            .crossPlatformHoverEffect()
            .disabled(code.count < CodeSlots.length || isJoining)
            // A label of the menu's own colours does not dim by itself.
            .opacity(code.count < CodeSlots.length ? 0.45 : 1)
            .accessibilityIdentifier(A11y.Online.confirmJoin)
            .morphs(as: .trailing)
            .transition(.menuWordsReplace)
        case .searching:
            EmptyView()
        }
    }

    /// What the code is typed into. The slots show it, so the field itself is kept out of sight
    /// behind them and only lends its keyboard. Drawn clear rather than at no opacity, which would
    /// take it from VoiceOver, which types into the field it is on, and from the UI tests. An empty
    /// prompt, or the label would show as one, grey, between the buttons.
    private var codeField: some View {
        TextField(text: $typed, prompt: Text(verbatim: "")) { Text("Game Code") }
            .textFieldStyle(.plain)
            .foregroundStyle(.clear)
            .tint(.clear)
            .focused($isTyping)
            .autocorrectionDisabled()
            .crossPlatformASCIICapableKeyboard()
            #if os(iOS)
            .textInputAutocapitalization(.characters)
            .submitLabel(.join)
            #endif
            // Only what cannot be part of a code is taken out. Letters are left in the case they
            // came in, and made capitals in `code`: writing to a field while it is typed into
            // drops the keys that land meanwhile.
            .onChange(of: typed) {
                if code != typed.uppercased() { typed = code }
            }
            .onChange(of: isTyping) {
                // Put away with nothing typed: Enter Code and Bluetooth again.
                if !isTyping, stage == .typing, typed.isEmpty, !isJoining {
                    withAnimation(.snappy) { stage = .choosing }
                }
            }
            .onSubmit(join)
            .allowsHitTesting(false)
            .accessibilityIdentifier(A11y.Online.codeField)
    }

    // MARK: - Doing

    private func enterCode() {
        withAnimation(.snappy) { stage = .typing }
        isTyping = true
    }

    private func join() {
        guard code.count == CodeSlots.length, !isJoining else { return }
        isJoining = true
        Task {
            do {
                let match = try await lobby.join(code)
                isTyping = false
                start(.online(match))
            } catch OnlineLobby.Failure.noSuchGame {
                error = String(localized: "No game has that code.")
            } catch OnlineLobby.Failure.gameIsFull {
                error = String(localized: "Someone has already joined that game.")
            } catch {
                self.error = error.onlineMessage(otherwise: "Failed to join the game.")
            }
            isJoining = false
        }
    }

    /// An invite link's code (`GameLink`, sent here by `HomeView`): the slots show it, with the
    /// spinner, and Join takes it, as if the player had typed it in. Looking nearby stops.
    private func acceptInvite() {
        guard let invited = quickActions.pendingInvite else { return }
        quickActions.pendingInvite = nil
        guard !started, !isJoining else { return }
        nearbyMatch?.leave()
        nearbyMatch = nil
        typed = invited
        withAnimation(.snappy) { stage = .typing }
        join()
    }

    private func start(_ game: GameSetup) {
        guard !started else { return }
        started = true
        play(game)
    }

    private func search() {
        nearbyMatch = nearby.search()
        withAnimation(.snappy) { stage = .searching }
    }

    /// Puts away the code and the search.
    private func reset() {
        isTyping = false
        nearbyMatch?.leave()
        nearbyMatch = nil
        typed = ""
        stage = .choosing
    }
}

/// Join's featured button while Bluetooth looks for someone: what it is doing, or why it cannot.
private struct NearbyStatus: View {
    let match: NearbyMatch?

    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 2 * scale) {
            HStack(spacing: 8 * scale) {
                if trouble == nil {
                    MenuButtonSpinner()
                        .controlSize(.small)
                }
                Text(title)
                    .font(.system(size: 24 * scale, weight: .semibold, design: .serif))
            }
            Text(caption)
                .font(.system(size: 13 * scale, weight: .medium))
                .opacity(0.85)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .menuButtonFace(.filled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.Online.nearbyStatus)
    }

    private var trouble: NearbyTrouble? { match?.trouble }

    private var title: LocalizedStringKey {
        switch trouble {
        case nil: "Searching Nearby"
        case .off: "Bluetooth Is Off"
        case .denied: "Bluetooth Not Allowed"
        case .unsupported: "No Bluetooth"
        }
    }

    private var caption: LocalizedStringKey {
        switch trouble {
        case nil: "Ask a friend to press Bluetooth too"
        case .off: "Turn it on in Control Center"
        #if os(macOS)
        case .denied: "Allow it for Hex Chess in System Settings"
        #else
        case .denied: "Allow it for Hex Chess in Settings"
        #endif
        case .unsupported: "This device can't play nearby"
        }
    }
}
