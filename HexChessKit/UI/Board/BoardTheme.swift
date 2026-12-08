import SwiftUI

/// The board's sizes and motions, and the red of a check. Its colours are the player's
/// `AppTheme`'s.
enum BoardTheme {
    static let check = Color.red

    /// A piece's width, in tile radii.
    static let pieceScale: CGFloat = 1.7
    static let liftedScale: CGFloat = 1.25

    static let slide = Animation.easeInOut(duration: 0.25)
    static let drop = Animation.snappy(duration: 0.2)
    static let turn = Animation.easeInOut(duration: 0.5)

    /// A checkmated king waits for the mating piece to arrive, then hops, turning half a circle in
    /// the air, and lands upside down; its tile then turns red, over `mateTileFade`. With less
    /// motion it is simply upside down, and the tile turns red as the piece arrives.
    static let toppleWait = 0.3
    static let toppleFlight = 0.62
    static let mateTileFade = 0.35
    static func mateTile(reducesMotion: Bool) -> Animation {
        .easeIn(duration: mateTileFade).delay(reducesMotion ? 0.25 : toppleWait + toppleFlight)
    }
}
