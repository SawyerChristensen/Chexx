import SwiftUI
import Testing
import HexChessUI

/// The themes' colours: that each reads where it is drawn, in light and dark mode, so a new theme
/// or a retouched one cannot quietly lose its legal-move dots or its coordinates. The bars are
/// what beige, the first theme, reaches.
@MainActor struct AppThemeTests {
    /// The menu's background: white, and the system's dark grey.
    static let white = RGB(1, 1, 1)
    static let darkGrey = RGB(0x1C / 255, 0x1C / 255, 0x1E / 255)

    /// What is stored is the id: renaming one would lose every player's choice.
    @Test func theIdsAreTheStoredOnes() {
        #expect(AppTheme.allCases.map(\.rawValue) == ["beige", "green", "blue"])
        #expect(AppTheme(rawValue: "walnut") == nil)
    }

    /// Beige is 1.x's board, and what a player who never chooses keeps.
    @Test func beigeIsTheBoardAsItWas() {
        #expect(AppTheme.beige.tiles.map(RGB.init) == [
            RGB(hex: 0xE8AB6F), RGB(hex: 0xD18B47), RGB(hex: 0xFFCE9E),
        ])
        #expect(RGB(AppTheme.beige.accent) == RGB(hex: 0xE8AB6F))
    }

    @Test(arguments: AppTheme.allCases)
    func theThreeShadesStandApart(_ theme: AppTheme) {
        let tiles = theme.tiles.map(RGB.init)
        #expect(tiles.count == 3)
        for (a, b) in [(0, 1), (0, 2), (1, 2)] {
            #expect(tiles[a].difference(from: tiles[b]) > 12)
        }
    }

    /// Over the last move's two tiles the tint shows on every shade, and a legal move's dot shows
    /// on every tile, tinted or not.
    @Test(arguments: AppTheme.allCases)
    func theLastMoveAndTheDotsShowOnEveryTile(_ theme: AppTheme) {
        let tiles = theme.tiles.map(RGB.init)
        let lastMove = RGBA(theme.lastMove), target = RGBA(theme.target)
        let lit = tiles.map { lastMove.over($0) }
        for (tile, tinted) in zip(tiles, lit) {
            #expect(tinted.difference(from: tile) > 20)
        }
        for tile in tiles + lit {
            #expect(target.over(tile).difference(from: tile) > 15)
        }
    }

    /// The coordinates round the board, and the words of an outlined button or a chosen option.
    @Test(arguments: AppTheme.allCases)
    func theWordsReadInLightAndDarkMode(_ theme: AppTheme) {
        #expect(RGB(theme.coordinates(in: .light)).contrast(with: Self.white) >= 4.5)
        #expect(RGB(theme.coordinates(in: .dark)).contrast(with: Self.darkGrey) >= 4.5)
        #expect(RGB(theme.words(in: .light)).contrast(with: Self.white) >= 4.5)
        #expect(RGB(theme.words(in: .dark)).contrast(with: Self.darkGrey) >= 4.5)
    }

    /// A filled button's words: white on the accent in light mode, as beige has them, and the dark
    /// grey on it in dark mode.
    @Test(arguments: AppTheme.allCases)
    func aFilledButtonsWordsRead(_ theme: AppTheme) {
        let accent = RGB(theme.accent)
        #expect(accent.contrast(with: Self.white) >= 2)
        #expect(accent.contrast(with: Self.darkGrey) >= 4.5)
    }
}

/// A colour's sRGB components, from 0 to 1.
struct RGB: Equatable {
    let red, green, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    init(hex: UInt32) {
        self.init(
            Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    init(_ color: Color) {
        let resolved = color.resolve(in: EnvironmentValues())
        self.init(Double(resolved.red), Double(resolved.green), Double(resolved.blue))
    }

    static func == (a: RGB, b: RGB) -> Bool {
        abs(a.red - b.red) < 0.002 && abs(a.green - b.green) < 0.002 && abs(a.blue - b.blue) < 0.002
    }

    /// WCAG's contrast ratio, from 1 to 21.
    func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// How different the two look (CIE76 ΔE in L*a*b*): about 2 is just noticeable; beige's tiles
    /// are 14 apart and more.
    func difference(from other: RGB) -> Double {
        let (a, b) = (lab, other.lab)
        return ((a.0 - b.0) * (a.0 - b.0) + (a.1 - b.1) * (a.1 - b.1) + (a.2 - b.2) * (a.2 - b.2)).squareRoot()
    }

    private var linear: (Double, Double, Double) {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return (linear(red), linear(green), linear(blue))
    }

    private var luminance: Double {
        let (r, g, b) = linear
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private var lab: (Double, Double, Double) {
        let (r, g, b) = linear
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? pow(t, 1.0 / 3) : 7.787 * t + 16.0 / 116 }
        return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
    }
}

/// A colour with its opacity, to lay over another.
struct RGBA {
    let color: RGB
    let opacity: Double

    init(_ color: Color) {
        let resolved = color.resolve(in: EnvironmentValues())
        self.color = RGB(Double(resolved.red), Double(resolved.green), Double(resolved.blue))
        opacity = Double(resolved.opacity)
    }

    func over(_ below: RGB) -> RGB {
        func mix(_ top: Double, _ bottom: Double) -> Double { top * opacity + bottom * (1 - opacity) }
        return RGB(mix(color.red, below.red), mix(color.green, below.green), mix(color.blue, below.blue))
    }
}
