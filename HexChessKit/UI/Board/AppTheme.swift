import SwiftUI

/// The colours the board is drawn in, and what goes with them: the menu's buttons and pickers, the
/// icons in the top bar, a game's bars and its game-over card, the Live Activity. Chosen in
/// Settings, as a row of swatches; beige, 1.x's, until then.
///
/// Views read it from the environment (`appTheme`), which the app sets from the stored choice, so
/// a new choice redraws everything at once. What shows no board keeps its own colours: the streak's
/// flame, the leaderboard's medals, the red of a check.
public enum AppTheme: String, CaseIterable, Codable, Sendable {
    /// The id is what is stored: never rename one. Settings calls them Honey, Fern and Navy
    /// (`ThemePicker`), in that order.
    case beige, green, blue

    /// The tiles' three shades, by `BoardShape.shade(of:)`: the middle one, the darkest, the
    /// lightest.
    public var tiles: [Color] {
        switch self {
        case .beige: [Color(hex: 0xE8AB6F), Color(hex: 0xD18B47), Color(hex: 0xFFCE9E)]
        case .green: [Color(hex: 0xB0C48C), Color(hex: 0x7E9E5C), Color(hex: 0xE9EDCD)]
        case .blue: [Color(hex: 0xA6B9CA), Color(hex: 0x7A93AB), Color(hex: 0xDDE5EC)]
        }
    }

    /// The lightest tile: a filled menu button under the Mac's pointer.
    public var lightTile: Color { tiles[2] }

    /// For what is filled, framed or picked out: the page's main button, an outlined button's
    /// frame, the top bar's icons, a piece to promote to. Beige's is its middle tile.
    public var accent: Color {
        switch self {
        case .beige: Color(hex: 0xE8AB6F)
        case .green: Color(hex: 0x7FA650)
        case .blue: Color(hex: 0x7392B2)
        }
    }

    /// The accent darkened, for words on white, where the accent itself is too faint to read: an
    /// outlined button's, a chosen option's. In dark mode the accent itself reads.
    public func words(in colorScheme: ColorScheme) -> Color {
        guard colorScheme == .light else { return accent }
        return switch self {
        case .beige: Color(hex: 0xA3662E)
        case .green: Color(hex: 0x4C7529)
        case .blue: Color(hex: 0x3F5F80)
        }
    }

    /// Over the two tiles of the last move: a pale gold, which keeps the tiles' three shades apart
    /// and differs from every one of them.
    public var lastMove: Color {
        switch self {
        case .beige: Color(red: 1, green: 0.93, blue: 0.38).opacity(0.5)
        case .green: Color(red: 1, green: 0.96, blue: 0.40).opacity(0.55)
        case .blue: Color(red: 1, green: 0.93, blue: 0.43).opacity(0.55)
        }
    }

    /// The dot on a tile the piece picked up may move to, and the star on one a pawn would be
    /// promoted on: the darkest tile's hue, nearly black, that every shade of tile shows through.
    public var target: Color {
        switch self {
        case .beige: Color(red: 0.22, green: 0.11, blue: 0.02).opacity(0.3)
        case .green: Color(red: 0.09, green: 0.16, blue: 0.04).opacity(0.33)
        case .blue: Color(red: 0.05, green: 0.09, blue: 0.17).opacity(0.33)
        }
    }

    /// A file's letter or a rank's number round the board's edge: on a light background the
    /// darkest tile, darkened to read at that size; on a dark one the middle tile.
    public func coordinates(in colorScheme: ColorScheme) -> Color {
        guard colorScheme == .light else { return tiles[0] }
        return switch self {
        case .beige: Color(hex: 0xA3662E)
        case .green: Color(hex: 0x587D3A)
        case .blue: Color(hex: 0x4A6886)
        }
    }
}

extension EnvironmentValues {
    /// What the board and what goes with it are drawn in. The app sets it from the player's choice;
    /// elsewhere (the iMessage app, a preview) it is beige.
    @Entry public var appTheme: AppTheme = .beige
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
