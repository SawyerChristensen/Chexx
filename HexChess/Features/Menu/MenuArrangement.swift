import SwiftUI

/// How the Play tab shares its space between the logo and the buttons.
///
/// Flat, the two are one group a fixed gap apart: the logo over the buttons where the space is
/// upright, beside them where it is wide. Partly folded (an iPhone Duo open like a book, or like a
/// laptop), the screen is two halves with the fold between them: the logo takes the middle of the
/// half before the fold and the buttons the middle of the half after it, so nothing sits on the
/// fold (`MenuFold`); held like a laptop, the page's options go up beside the logo (`MenuLayout`).
/// As the device folds and unfolds, the parts glide between the arrangements (`PlayTab`).
nonisolated enum MenuArrangement: Equatable {
    /// The logo over the buttons.
    case stacked
    /// The logo beside the buttons.
    case sideBySide
    /// The logo before the fold, the buttons after it.
    case folded(MenuFold)

    /// The arrangement for a space of `size`, given the band where its screen folds, if it does
    /// (`MenuFold.band(in:)`).
    init(size: CGSize, fold band: CGRect?) {
        if let band, let fold = MenuFold(band: band, in: size) {
            self = .folded(fold)
        } else if size.width > size.height && size.width >= Self.sideBySideWidth {
            self = .sideBySide
        } else {
            self = .stacked
        }
    }

    /// The narrowest space the logo stands beside the buttons in, if it is wider than tall.
    static let sideBySideWidth: CGFloat = 720

    /// How much larger than on a phone the menu is drawn (`MenuScale`). Folded, the buttons' half
    /// is the space they have.
    @MainActor func scale(for size: CGSize) -> CGFloat {
        switch self {
        case .stacked: MenuScale.scale(for: size, sideBySide: false)
        case .sideBySide: MenuScale.scale(for: size, sideBySide: true)
        case .folded(let fold): MenuScale.scale(for: fold.halves(in: size).after.size, sideBySide: false)
        }
    }
}

/// Where a partly folded screen divides the Play tab: the band to keep clear, and the two halves
/// either side of it.
///
/// While an iPhone Duo is partly open, the system reports the fold as a reserved region of the
/// `.division` kind: a band down the middle of the inner display held like a book, across it held
/// like a laptop, margins for anything that can be tapped included. Flat or closed, it reports
/// none, and the menu lays out as on any other screen.
nonisolated struct MenuFold: Equatable {
    /// The band, in the Play tab's space, from its top leading corner.
    let band: CGRect
    /// The fold runs down the screen, so the halves are side by side; otherwise one is above the
    /// other.
    let isVertical: Bool

    /// The menu's margins at the edges of the space, as when it is flat (`PlayTab`).
    static let margins = CGSize(width: 20, height: 16)

    /// Nil unless `band` divides a space of `size` into two halves that each take at least a
    /// quarter of it: a fold near one edge (a window that only just crosses it) leaves no room for
    /// a half of the menu.
    init?(band: CGRect, in size: CGSize) {
        let isVertical = band.height >= band.width
        let length = isVertical ? size.width : size.height
        let before = isVertical ? band.minX : band.minY
        let after = length - (isVertical ? band.maxX : band.maxY)
        guard min(before, after) >= length / 4 else { return nil }
        self.band = band
        self.isVertical = isVertical
    }

    /// The halves of a space of `size` either side of the band, less the menu's margins at the
    /// space's edges. The band brings its own margins.
    func halves(in size: CGSize) -> (before: CGRect, after: CGRect) {
        let margin = Self.margins
        if isVertical {
            let top = margin.height, height = size.height - 2 * margin.height
            return (
                CGRect(x: margin.width, y: top, width: band.minX - margin.width, height: height),
                CGRect(x: band.maxX, y: top, width: size.width - margin.width - band.maxX, height: height))
        } else {
            let leading = margin.width, width = size.width - 2 * margin.width
            return (
                CGRect(x: leading, y: margin.height, width: width, height: band.minY - margin.height),
                CGRect(x: leading, y: band.maxY, width: width, height: size.height - margin.height - band.maxY))
        }
    }

    /// The band where the screen `space` is on folds, in `space`'s coordinates; nil unless the
    /// device is partly open and the fold crosses `space`. Query it while laying out, as Apple
    /// asks, not from the hinge's angle.
    static func band(in space: GeometryProxy) -> CGRect? {
        guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
        let bounds = CGRect(origin: .zero, size: space.size)
        return space.reservedRegions(kind: .division)
            .first { $0.isActive && $0.frame.intersects(bounds) }?
            .frame
    }
}
