import Foundation
import QuartzCore

/// Asks the screen for its fastest refresh while a finger is on the board, and only then.
///
/// A ProMotion screen runs as fast as something on it asks, and touches arrive at the screen's
/// rate. Dragging a piece is plain state changes, not an animation, so nothing asked: on an iPhone
/// 17, the phase 5 trial saw iOS switch between 60 and 120 updates a second in the middle of a
/// drag. A display link that asks for 120 holds the rate up, and does no work of its own.
///
/// It must stop when the finger lifts. A link left running keeps the screen at 120 and drains the
/// battery. On a Mac this does nothing.
@MainActor
final class FrameRateRequest {
    #if os(iOS)
    private var link: CADisplayLink?
    #endif

    func set(active: Bool) {
        #if os(iOS)
        if active, link == nil {
            let link = CADisplayLink(target: FrameTick(), selector: #selector(FrameTick.tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !active {
            link?.invalidate()
            link = nil
        }
        #endif
    }
}

#if os(iOS)
/// What the display link calls each frame. There is nothing to do; asking is the point.
private final class FrameTick: NSObject {
    @objc func tick(_ link: CADisplayLink) {}
}
#endif
