import SwiftUI

enum BoardTheme {
    /// By `BoardShape.shade(of:)`.
    static let tiles = [
        Color(red: 0xE8 / 255, green: 0xAB / 255, blue: 0x6F / 255),
        Color(red: 0xD1 / 255, green: 0x8B / 255, blue: 0x47 / 255),
        Color(red: 0xFF / 255, green: 0xCE / 255, blue: 0x9E / 255),
    ]
    static let target = Color.yellow
    static let check = Color.red
    /// For buttons and panels over the board.
    static let accent = tiles[0]

    /// A piece's width, in tile radii.
    static let pieceScale: CGFloat = 1.7
    static let liftedScale: CGFloat = 1.25

    static let slide = Animation.easeInOut(duration: 0.25)
    static let drop = Animation.snappy(duration: 0.2)
    static let turn = Animation.easeInOut(duration: 0.5)
}
