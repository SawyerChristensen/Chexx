import HexChessCore
import Observation
import SwiftUI

/// Where the finger is. Kept apart from the rest of the board's state so that moving a piece
/// redraws that piece and nothing else.
@Observable @MainActor
final class DragTracker {
    var location: CGPoint?
}

struct BoardPieces: View {
    let pieces: [PlacedPiece]
    let variant: Variant
    let layout: BoardLayout
    let lifted: Cell?
    /// The pieces the one picked up may take, which glow.
    let takeable: Set<Cell>
    let lastMovedTo: Cell?
    let hint: BoardHint?
    /// The king checkmated, toppled.
    let toppled: Cell?
    /// How far the board is turned, so the pieces can stay upright.
    let turn: Angle
    let drag: DragTracker
    let reducesMotion: Bool

    var body: some View {
        ZStack {
            ForEach(pieces) { placed in
                let isLifted = placed.cell == lifted
                let isHinted = placed.cell == hint?.cell
                let isToppled = placed.cell == toppled
                BoardPiece(
                    image: PieceImage(piece: placed.piece, variant: variant),
                    size: layout.radius * BoardTheme.pieceScale,
                    home: layout.center(of: placed.cell),
                    isLifted: isLifted,
                    isTakeable: takeable.contains(placed.cell),
                    glowReach: layout.radius * BoardTheme.captureGlowReach,
                    hint: isHinted ? hint?.count : nil,
                    isToppled: isToppled,
                    turn: turn,
                    drag: drag,
                    reducesMotion: reducesMotion
                )
                // Over its neighbours, which a hinted or toppling piece overlaps as it rises.
                .zIndex(isLifted ? 2 : isHinted || isToppled ? 1.5 : placed.cell == lastMovedTo ? 1 : 0)
                .transition(.opacity)
            }
        }
        // When what holds the board animates its size, the pieces glide with the tiles, which
        // are scaled to the board's frame of the moment (`BoardTiles`).
        .animation(reducesMotion ? nil : BoardTheme.slide, value: pieces)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BoardPiece: View {
    let image: PieceImage
    let size: CGFloat
    let home: CGPoint
    let isLifted: Bool
    let isTakeable: Bool
    let glowReach: CGFloat
    /// The hint's count while one points to this piece.
    let hint: Int?
    let isToppled: Bool
    let turn: Angle
    let drag: DragTracker
    let reducesMotion: Bool

    var body: some View {
        let drop = reducesMotion ? nil : BoardTheme.drop
        image
            .frame(width: size, height: size)
            // Innermost, so that its coming and going remakes the picture alone.
            .modifier(CaptureGlow(isOn: isTakeable, reach: glowReach, reducesMotion: reducesMotion))
            .modifier(Wobble(isOn: isLifted && !reducesMotion))
            .modifier(HintWiggle(hint: hint, reducesMotion: reducesMotion))
            .modifier(Topple(isOn: isToppled, height: size, reducesMotion: reducesMotion))
            .scaleEffect(isLifted ? BoardTheme.liftedScale : 1)
            .animation(drop, value: isLifted)
            .rotationEffect(-turn)
            // Keeps pace with the board even when the piece is also being dropped.
            .animation(reducesMotion ? nil : BoardTheme.turn, value: turn)
            .position(isLifted ? drag.location ?? home : home)
            .animation(drop, value: isLifted)
    }
}

/// A picked-up piece trembles, in a game and on a Learn board (`LessonBoard`).
///
/// The animator is there whether the piece trembles or not, so that putting it down does not make
/// it a view anew: made anew in an `if`, it was cross-faded with the trembling one as it set off,
/// and on an iPhone 17 a Learn piece's glide froze for 40 to 50 ms as it began (Instruments,
/// December 2026).
struct Wobble: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        let isOn = isOn
        return content.keyframeAnimator(initialValue: 0.0, repeating: isOn) { piece, angle in
            piece.rotationEffect(.radians(isOn ? angle : 0))
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(.pi / 64, duration: 0.05)
                LinearKeyframe(-.pi / 64, duration: 0.1)
                LinearKeyframe(0, duration: 0.05)
            }
        }
    }
}

/// A piece the one picked up may take glows red round its own outline, the glow swelling and
/// fading over and over while it may be taken (Sawyer, December 2026), as the checking piece's
/// tile breathes (`BoardGlow`); with less motion it glows still.
struct CaptureGlow: ViewModifier {
    let isOn: Bool
    /// How far the glow reaches past the piece's outline.
    let reach: CGFloat
    let reducesMotion: Bool

    func body(content: Content) -> some View {
        if !isOn {
            content
        } else if reducesMotion {
            glowing(content, strength: 0.8)
        } else {
            content.phaseAnimator([0.3, 1.0]) { piece, strength in
                glowing(piece, strength: strength)
            } animation: { _ in .easeInOut(duration: BoardTheme.captureGlowBreath) }
        }
    }

    /// Two shadows of the piece's shape: a tight one that lights its outline and a wide one that
    /// spreads the light, which one alone, as soft as that, leaves faint.
    private func glowing(_ piece: some View, strength: Double) -> some View {
        let color = BoardTheme.capture.opacity(strength)
        return piece
            .shadow(color: color, radius: reach * 0.35)
            .shadow(color: color, radius: reach)
    }
}

/// The piece a hint points to rises a little and rocks on its base, twice, as if nudged; with
/// less motion it fades and comes back twice instead. Again each time the hint's count changes.
struct HintWiggle: ViewModifier {
    let hint: Int?
    let reducesMotion: Bool

    /// How far it leans each way.
    private static let tilt = 12.0

    struct Pose {
        var degrees = 0.0
        var scale = 1.0
        var opacity = 1.0
    }

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Pose(), trigger: hint) { piece, pose in
            // A piece the hint has left is still, though its keyframes run on once more.
            let pose = hint == nil ? Pose() : pose
            piece
                .scaleEffect(pose.scale)
                .rotationEffect(.degrees(pose.degrees), anchor: .bottom)
                .opacity(pose.opacity)
        } keyframes: { _ in
            let tilt = reducesMotion ? 0 : Self.tilt
            let rise = reducesMotion ? 1 : 1.15
            let fade = reducesMotion ? 0.3 : 1
            // The springs have no duration: one given a shorter one than it takes to settle stops
            // where it is, and the piece stayed 2.6° to the left and 3% too large.
            KeyframeTrack(\.scale) {
                CubicKeyframe(rise, duration: 0.12)
                LinearKeyframe(rise, duration: 0.44)
                SpringKeyframe(1)
            }
            KeyframeTrack(\.degrees) {
                LinearKeyframe(0, duration: 0.06)
                CubicKeyframe(tilt, duration: 0.1)
                CubicKeyframe(-tilt, duration: 0.13)
                CubicKeyframe(tilt, duration: 0.13)
                CubicKeyframe(-tilt, duration: 0.13)
                SpringKeyframe(0)
            }
            KeyframeTrack(\.opacity) {
                CubicKeyframe(fade, duration: 0.2)
                CubicKeyframe(1, duration: 0.2)
                CubicKeyframe(fade, duration: 0.2)
                CubicKeyframe(1, duration: 0.2)
            }
        }
    }
}

/// A checkmated king hops a little, turning a quarter of a circle in the air, and lands on its
/// side, fallen to the right, where it stays (Sawyer, December 2026, in place of upside down)
/// (`BoardTheme.toppleWait`, `toppleFlight`). A board that shows a mate from the start, or with
/// less motion, has it on its side at once; one stepped back from the mate has it upright at once.
private struct Topple: ViewModifier {
    let isOn: Bool
    /// The piece's size: it rises a fraction of its own height.
    let height: CGFloat
    let reducesMotion: Bool

    /// How far it turns: clockwise, so it falls to the right.
    private static let fallen = 90.0

    struct Flight {
        /// Still to turn before it is on its side.
        var degrees = 0.0
        /// How high it is, in its own heights.
        var rise = 0.0
        var scale = 1.0
    }

    func body(content: Content) -> some View {
        // Read here: the closures are `Sendable`, and `fallen` is the main actor's.
        let fallen = Self.fallen
        return content.keyframeAnimator(initialValue: Flight(), trigger: isOn) { piece, flight in
            let flight = isOn && !reducesMotion ? flight : Flight()
            piece
                .scaleEffect(flight.scale)
                .rotationEffect(.degrees((isOn ? fallen : 0) + flight.degrees))
                .offset(y: -flight.rise * height)
        } keyframes: { _ in
            let wait = BoardTheme.toppleWait
            let up = BoardTheme.toppleFlight * 0.52
            let down = BoardTheme.toppleFlight - up
            KeyframeTrack(\.degrees) {
                MoveKeyframe(-fallen)
                LinearKeyframe(-fallen, duration: wait)
                CubicKeyframe(0, duration: up + down)
            }
            KeyframeTrack(\.rise) {
                MoveKeyframe(0)
                LinearKeyframe(0, duration: wait)
                CubicKeyframe(0.4, duration: up)
                CubicKeyframe(0, duration: down)
                // A little bounce as it lands.
                CubicKeyframe(0.05, duration: 0.08)
                CubicKeyframe(0, duration: 0.08)
            }
            KeyframeTrack(\.scale) {
                MoveKeyframe(1)
                LinearKeyframe(1, duration: wait)
                CubicKeyframe(1.1, duration: up)
                CubicKeyframe(1, duration: down)
            }
        }
        // On its side, or upright again, at once: never turned by an animation the change came
        // with, such as the mating piece's slide, which would spin it the wrong way first.
        .animation(nil, value: isOn)
    }
}
