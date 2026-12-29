import SwiftUI

/// What VoiceOver says without being asked: a move that was played, a draw that was offered, a
/// search that failed. A sighted player sees these happen; without this, a player who cannot hears
/// a click and has to go and look for what changed. Nothing is said, and nothing done, while
/// VoiceOver is off. What takes the place of what the player was on is not said but gone to
/// (`takesVoiceOverFocus`).
@MainActor
public enum Speech {
    /// How the words get on with whatever VoiceOver is already saying.
    public enum Urgency: Sendable {
        /// After it: something that goes with what was just said.
        case queued
        /// In its place, and may itself be cut off.
        case normal
        /// In its place, and said to the end: the opponent's move, which nothing here led up to.
        case urgent
    }

    public static func say(_ words: String, _ urgency: Urgency = .normal) {
        guard !words.isEmpty else { return }
        AccessibilityNotification.Announcement(announcement(words, urgency)).post()
    }

    nonisolated static func announcement(_ words: String, _ urgency: Urgency) -> AttributedString {
        var said = AttributedString(words)
        said.accessibilitySpeechAnnouncementPriority = switch urgency {
        case .queued: .low
        case .normal: .default
        case .urgent: .high
        }
        return said
    }

    /// Several things as one sentence after another: "Pawn to e6. Check!". Said one by one, each
    /// would cut the one before it short.
    public nonisolated static func sentences(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }
}
