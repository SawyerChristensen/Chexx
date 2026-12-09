import SwiftUI

/// The board's sizes and motions, and the reds of a check and a piece that may be taken. Its
/// other colours are the player's `AppTheme`'s.
enum BoardTheme {
    static let check = Color.red
    /// The glow round a piece the one picked up may take (`CaptureGlow`), the same in every theme.
    static let capture = Color.red
    /// How far that glow reaches past the piece, in tile radii, and how long it takes to swell or
    /// fade.
    static let captureGlowReach: CGFloat = 0.22
    static let captureGlowBreath = 0.8

    /// A piece's width, in tile radii.
    static let pieceScale: CGFloat = 1.7
    static let liftedScale: CGFloat = 1.25

    static let slide = Animation.easeInOut(duration: 0.25)
    static let drop = Animation.snappy(duration: 0.2)
    static let turn = Animation.easeInOut(duration: 0.5)

    /// A checkmated king waits for the mating piece to arrive, then hops a little, turning a
    /// quarter of a circle in the air, and lands on its side; its tile then turns red, over
    /// `mateTileFade`. With less motion it is simply on its side, and the tile turns red as the
    /// piece arrives. The hop is low, so it is quick.
    static let toppleWait = 0.3
    static let toppleFlight = 0.5
    static let mateTileFade = 0.35
    static func mateTile(reducesMotion: Bool) -> Animation {
        .easeIn(duration: mateTileFade).delay(reducesMotion ? 0.25 : toppleWait + toppleFlight)
    }
}
