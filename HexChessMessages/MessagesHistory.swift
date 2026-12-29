import HexChessFormats

/// Keeps the games on the table in the player's history (`GameHistory`), which the app shows in
/// their profile: in the App Group's folder, each as an "iMessage opponent"'s, since whom the
/// player is texting is nobody's business but theirs (Sawyer, December 2026).
///
/// Written off the main thread, one after another: which game a bubble goes on from is found by
/// reading those already kept, and a tapped bubble's window has no time to spare as it opens.
@MainActor
final class MessagesHistory {
    private let history: GameHistory
    private var writing: Task<Void, Never>?

    init(_ history: GameHistory) {
        self.history = history
    }

    /// The game as the bubble opened has it, or as a move made here has left it.
    func keep(_ game: MessageGame) {
        write { $0.keep(game) }
    }

    /// The last move made here, whose bubble was deleted from the message field instead of sent.
    func takeBack(_ game: MessageGame) {
        write { $0.takeBack(game) }
    }

    private func write(_ change: @escaping @Sendable (GameHistory) -> Void) {
        let earlier = writing
        writing = Task.detached(priority: .userInitiated) { [history] in
            await earlier?.value
            change(history)
        }
    }
}
