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
}
