import SwiftUI

extension View {
    /// VoiceOver goes to this view as it appears, and reads it: the headline of a card that came up
    /// over the board, the first answer to a question a row of buttons has turned into. Left to
    /// itself VoiceOver stays by whatever was there before, or goes back to the top of the screen,
    /// and the player has to find out that anything came.
    public func takesVoiceOverFocus() -> some View {
        modifier(VoiceOverFocusOnAppearing())
    }
}

/// How long a view that has just come takes to be there for VoiceOver to go to: sooner, it is not
/// yet among what VoiceOver knows of, and the focus asked for is quietly dropped.
public let voiceOverSettling = Duration.milliseconds(350)

private struct VoiceOverFocusOnAppearing: ViewModifier {
    @AccessibilityFocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($isFocused)
            .task {
                do { try await Task.sleep(for: voiceOverSettling) } catch { return }
                isFocused = true
            }
    }
}
