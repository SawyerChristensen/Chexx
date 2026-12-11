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
        content
            .environment(handoff)
            .overlay {
                if handoff.isCovering {
                    LaunchCurtain(handoff: handoff)
                }
            }
    }
}

/// The launch screen, drawn again over the window, then played out (Sawyer, December 2026): the
/// king glides to the tile nearest the menu's logo and grows into it, as the tiles fade from that
/// one outwards, ring by ring, and the menu shows through (`LaunchChoreography`). Its first frame
/// is the launch picture, so the moment iOS takes the picture away is never seen. iOS keeps the
/// launch screen over the window until the window, once active, shows something new, and then
/// fades it out: so the board shows it something new at once, a change no eye sees (`nudged`),
/// and begins as that fade ends. Begun any sooner, the king set off under the fading picture. It
/// takes every touch until it is gone, a little over a second later. Each window plays its own,
/// as iOS shows each the launch screen.
struct LaunchCurtain: View {
    /// UI tests and the unit tests' host skip it, since it takes the first touches, unless the
    /// launch asks for it (`-launchAnimation`).
    static var plays: Bool {
        !AppEnvironment.isOffline || AppEnvironment.contains(.launchAnimation)
    }

    /// How long iOS takes to fade the launch screen out (a quarter of a second in the simulator).
    private static let launchScreenFade = Duration.milliseconds(300)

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
        .task(id: scenePhase) {
            guard scenePhase == .active, begun == nil else { return }
            nudged = true
            try? await Task.sleep(for: Self.launchScreenFade)
            guard !Task.isCancelled else { return }
            begun = .now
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
