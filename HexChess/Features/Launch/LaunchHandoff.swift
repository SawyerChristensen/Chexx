import CoreGraphics
import Observation

/// What the launch animation (`LaunchCurtain`) and the menu's logo tell each other, one for each
/// window: where the logo is, so the king can fly to it, and whether the king has landed, so the
/// logo can show. On the Mac, which has no launch screen, there is none.
@Observable
final class LaunchHandoff {
    /// The launch screen's board is still over the window.
    private(set) var isCovering: Bool
    /// The window's own views are built, under the board. Not for its first frame, which is the
    /// board alone: iOS makes the app active, and begins to take its launch picture away, only
    /// once the first frame is drawn, and the menu was most of that frame's work. They are built
    /// as that fade begins, unseen, and have its length to be laid out in (Sawyer, December
    /// 2026: the handover to the animation as quick as it can be).
    private(set) var showsWindow: Bool
    /// The window's own views have appeared under the board.
    var windowHasAppeared = false
    /// The board fades where it stands, the logo shown under it all along: Low Motion or Reduce
    /// Motion.
    var isStill = false
    /// The menu's logo, in the window's coordinates (`MenuHeader`).
    var logoFrame: CGRect?
    /// The Play tab is showing a page of the menu, not a game, and is the tab on screen.
    var menuIsShown = false

    init(isCovering: Bool) {
        self.isCovering = isCovering
        showsWindow = !isCovering
    }

    /// The menu hides its logo while the king is on its way there.
    var hidesLogo: Bool { isCovering && !isStill }

    /// Where the king ends: the logo, if it is on screen.
    var target: CGRect? { menuIsShown ? logoFrame : nil }

    /// The window under the board is laid out, and the king knows where he is going: to the logo,
    /// once it is placed, where the menu is shown.
    var windowIsReady: Bool { windowHasAppeared && (!menuIsShown || logoFrame != nil) }

    /// The window's own views are built under the board.
    func showWindow() {
        showsWindow = true
    }

    /// The king is where the logo is, and the board is gone: the logo shows in the same frame.
    func finish() {
        isCovering = false
    }
}
