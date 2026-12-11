#if os(iOS)
import HexChessUI
import SwiftUI
import UIKit

extension View {
    /// The launch screen's board over the window as the app opens, which then gives way to the
    /// menu (`LaunchChoreography`).
    func launchCurtain() -> some View {
        modifier(LaunchCurtainModifier())
    }
}

private struct LaunchCurtainModifier: ViewModifier {
    @State private var handoff = LaunchHandoff(isCovering: LaunchCurtain.plays)

    func body(content: Content) -> some View {
        // Beside the window, not an overlay on it: an overlay's board was made again when the
        // window under it was built, its wait for iOS's fade starting over (on an iPhone 17 the
        // king set off 46 ms late, in the simulator 120), and two boards drawn for a moment.
        ZStack {
            window(content)
            if handoff.isCovering {
                LaunchCurtain(handoff: handoff)
            }
        }
    }

    /// The window's own views, once the board has been drawn alone (`LaunchHandoff.showsWindow`).
    @ViewBuilder
    private func window(_ content: Content) -> some View {
        if handoff.showsWindow {
            content
                .environment(handoff)
                .onAppear { handoff.windowHasAppeared = true }
        } else {
            Color.clear
        }
    }
}

/// The launch screen, drawn again over the window, then played out (Sawyer, December 2026): the
/// king glides to the tile nearest the menu's logo and grows into it, as the tiles fade from that
/// one outwards, ring by ring, and the menu shows through (`LaunchChoreography`). Its first frame
/// is the launch picture, so the moment iOS takes the picture away is never seen. iOS keeps the
/// launch screen over the window until the window, once active, shows something new, and then
/// fades it out: so the board shows it something new in the very frame the app becomes active, a
/// change no eye sees (`nudged`), and begins as that fade ends. Begun any sooner, the king set off
/// under the fading picture. iOS makes the app active only once its first frame is drawn, so that
/// frame is the board alone, and the window's own views are built under it as the fade begins
/// (`LaunchHandoff.showsWindow`); the king sets off once the menu's logo is placed. It takes every
/// touch until it is gone, a little over a second later. Each window plays its own, as iOS shows
/// each the launch screen.
struct LaunchCurtain: View {
    /// UI tests and the unit tests' host skip it, since it takes the first touches, unless the
    /// launch asks for it (`-launchAnimation`).
    static var plays: Bool {
        !AppEnvironment.isOffline || AppEnvironment.contains(.launchAnimation)
    }

    /// How long after the nudge the king sets off: so that his first change is drawn in the very
    /// frame iOS's fade takes the last of the launch picture away, never one before it, or he
    /// moves under the fading picture, and not a frame after (Sawyer, December 2026). Measured
    /// frame by frame in the simulator, where the picture is a little more saturated than the
    /// board: the fade takes about 235 ms from its first frame, 7% of the picture is left in its
    /// last but one. Waiting 230 ms, the king's first change came in the frame the picture was
    /// gone in four launches of six and the frame after in two; waiting 300, five to seven after.
    private static let launchScreenFade = Duration.milliseconds(230)

    let handoff: LaunchHandoff

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    @State private var begun: Date?
    @State private var nudged = false

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            TimelineView(.animation(paused: begun == nil)) { timeline in
                let time = begun.map { timeline.date.timeIntervalSince($0) } ?? 0
                let choreography = choreography(in: proxy.size, at: origin)
                board(choreography, at: time)
                    .onChange(of: begun != nil && time >= choreography.duration, initial: true) { _, isOver in
                        if isOver { handoff.finish() }
                    }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .accessibilityHidden(true)
        .onAppear { handoff.isStill = reduceMotion || lowMotionEnabled }
        // Here, not in the task below, which starts only after this frame is drawn: a frame later,
        // and iOS's fade began a frame later.
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { nudged = true }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active, begun == nil else { return }
            // The frame with the nudge is drawn, and iOS's fade begins.
            let fadeIsOver = ContinuousClock.now + Self.launchScreenFade
            handoff.showWindow()
            // To the moment: left a tolerance, the system may wake a sleep up to a tenth of its
            // length late (on a Mac, 18 to 20 ms of 300; December 2026).
            try? await Task.sleep(until: fadeIsOver, tolerance: .zero)
            await windowIsReady()
            guard !Task.isCancelled else { return }
            begun = .now
        }
    }

    /// Waits, a frame at a time, for the window under the board to be laid out, the menu's logo
    /// placed (`LaunchHandoff.windowIsReady`), as a slower device may not have it by the time the
    /// fade is over. Not for more than a second: if it never is, the king fades where he stands.
    private func windowIsReady() async {
        let giveUp = ContinuousClock.now + .seconds(1)
        while !handoff.windowIsReady, ContinuousClock.now < giveUp, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(8))
        }
    }

    /// The window's board, the logo moved into the window's own coordinates.
    private func choreography(in size: CGSize, at origin: CGPoint) -> LaunchChoreography {
        // iOS picks the launch picture by the kind of device, an iPhone's or an iPad's, so this
        // follows the device and not the window's size.
        let side = UIDevice.current.userInterfaceIdiom == .pad ? LaunchGrid.padSide : LaunchGrid.phoneSide
        let logo = handoff.target?.offsetBy(dx: -origin.x, dy: -origin.y)
        return LaunchChoreography(
            grid: LaunchGrid(side: side, in: size), size: size, logo: logo, isStill: handoff.isStill)
    }

    private func board(_ choreography: LaunchChoreography, at time: TimeInterval) -> some View {
        ZStack {
            tiles(choreography, at: time)
            king(choreography.king(at: time))
        }
        // The change iOS waits for before it takes the launch screen away: a shade no eye sees.
        .opacity(nudged ? 0.999 : 1)
    }

    private func tiles(_ choreography: LaunchChoreography, at time: TimeInterval) -> some View {
        let grid = choreography.grid
        let stop = choreography.stop
        let step = choreography.step
        let shades = AppTheme.beige.tiles
        let hairline = 1 / displayScale
        return Canvas { context, size in
            for tile in grid.tiles(in: size) {
                let ring = grid.steps(from: stop, to: tile)
                let opacity = choreography.opacity(inRing: ring, at: time, step: step)
                guard opacity > 0 else { continue }
                let hexagon = grid.hexagon(tile)
                let colour = shades[grid.shade(of: tile)]
                if opacity < 1 {
                    // Its shade, faded: no stroke, which would outline it darker, and no layer of
                    // its own, which would be the size of the whole window, for each tile.
                    context.fill(hexagon, with: .color(colour.opacity(opacity)))
                } else {
                    // A hair of stroke in the tile's own shade, so that no seam shows where two
                    // tiles' smoothed edges meet, as in the launch picture.
                    context.fill(hexagon, with: .color(colour))
                    context.stroke(hexagon, with: .color(colour), lineWidth: hairline)
                }
            }
        }
    }

    private func king(_ king: LaunchChoreography.King) -> some View {
        let logo = Image("white_king_logo").resizable().scaledToFit()
        // The full-size logo is 136 points times the menu's scale (`MenuHeader`).
        let scale = king.frame.height / 136
        return ZStack {
            // On the board, the light-mode drawing, as the launch picture has it in dark mode too;
            // over the page, the page's own, outlined in white in dark mode.
            logo.environment(\.colorScheme, .light)
            logo.opacity(king.onPage)
        }
        .frame(width: king.frame.width, height: king.frame.height)
        // The faint shadow the menu's logo stands off the page on (`LogoAndButtons`).
        .shadow(color: .black.opacity(0.06 * king.onPage), radius: 12 * scale, y: 4 * scale)
        .opacity(king.opacity)
        .position(king.frame.centre)
    }
}
#endif
