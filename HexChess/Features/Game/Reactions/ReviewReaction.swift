import HexChessCore
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// After someone here beats the CPU, perhaps asks for an App Store review. `ReviewRequestManager`
/// decides whether this is the time; it asks once, on the second win.
@MainActor
struct ReviewReaction: GameReaction {
    let players: Players
    let reviews: any ReviewPrompting

    func handle(_ event: GameEvent, in game: Game) {
        guard case .ended(let outcome) = event, let winner = outcome.winner,
              players[winner] == .person, players[winner.opponent] == .cpu else { return }
        reviews.requestReviewAfterCPUWinIfAppropriate(in: Self.presentationContext)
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
