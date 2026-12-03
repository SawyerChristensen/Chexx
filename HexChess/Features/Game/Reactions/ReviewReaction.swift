import HexChessCore
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// After someone here beats the CPU or an online opponent, perhaps asks for an App Store review.
/// `ReviewRequestManager` decides whether this is the time: once, on the second win against the
/// CPU, and on every fifth online win.
@MainActor
struct ReviewReaction: GameReaction {
    let players: Players
    let reviews: any ReviewPrompting

    func handle(_ event: GameEvent, in game: Game) {
        guard case .ended(let outcome) = event, let winner = game.variant.winner(of: outcome),
              players[winner] == .person else { return }
        switch players[winner.opponent] {
        case .cpu: reviews.requestReviewAfterCPUWinIfAppropriate(in: Self.presentationContext)
        case .remote: reviews.requestReviewIfAppropriate(in: Self.presentationContext)
        case .person: break
        }
    }

    /// Where the review prompt appears: a window scene on iOS, a view controller on the Mac.
    private static var presentationContext: ReviewRequestManager.ReviewPresentationContext? {
        #if canImport(UIKit)
        UIApplication.shared.connectedScenes
            .first { $0.activationState == .foregroundActive } as? UIWindowScene
        #elseif os(macOS)
        NSApplication.shared.activeWindow?.contentViewController
        #endif
    }
}
