import HexChessUI
import SwiftUI

/// Settings ▸ Theme: a swatch for each `AppTheme`, a tile split three ways in its board's three
/// shades, its name under it, the chosen one framed in its accent. Choosing one redraws the app at
/// once (`ChosenTheme`).
///
/// One accessibility element holding a button per theme, the chosen one marked selected, as
/// `MenuPicker` is.
struct ThemePicker: View {
    @Binding var selection: AppTheme

    var body: some View {
        HStack(spacing: 12) {
            ForEach(AppTheme.allCases, id: \.self) { theme in
                swatch(theme)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Settings.themePicker)
    }

    private func swatch(_ theme: AppTheme) -> some View {
        let isChosen = theme == selection
        return Button {
            withAnimation(.snappy(duration: 0.2)) { selection = theme }
        } label: {
            VStack(spacing: 3) {
                ThemeSwatch(theme: theme)
                    .frame(width: 32, height: 28)
                    .padding(5)
                    .overlay {
                        if isChosen {
                            FlatHexagon()
                                .stroke(theme.accent, lineWidth: 2)
                                .transition(.opacity)
                        }
                    }
                Text(theme.name)
                    .font(.caption2.weight(isChosen ? .semibold : .regular))
                    .foregroundStyle(isChosen ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityLabel(Text(theme.name))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(A11y.Settings.theme(theme.rawValue))
    }
}

/// A flat-topped tile split from its middle into three, like a cube seen from a corner: the
/// lightest shade at the top left, the middle one down the right and the darkest at the lower left.
private struct ThemeSwatch: View {
    let theme: AppTheme

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { third in
                let color = Self.shade(of: third, in: theme)
                HexagonThird(third: third).fill(color)
                // Covers the hairline that smoothing leaves between two parts.
                HexagonThird(third: third).stroke(color, lineWidth: 0.5)
            }
        }
        .accessibilityHidden(true)
    }

    /// `AppTheme.tiles` is the middle shade, the darkest, the lightest.
    private static func shade(of third: Int, in theme: AppTheme) -> Color {
        switch third {
        case 0: theme.tiles[1]
        case 1: theme.tiles[0]
        default: theme.tiles[2]
        }
    }
}

/// A third of a flat-topped hexagon, from its middle to three of its corners: 0 the lower left,
/// 1 the right, 2 the top left. (The corners are counted from the left, counter-clockwise: the
/// hexagon mirrored along its vertical axis.)
private nonisolated struct HexagonThird: Shape {
    let third: Int

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width / 2, rect.height / CGFloat(3).squareRoot())
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func corner(_ index: Int) -> CGPoint {
            let angle = Double(index) * .pi / 3
            return CGPoint(x: center.x - radius * cos(angle), y: center.y + radius * sin(angle))
        }
        var path = Path()
        path.addLines([center, corner(2 * third), corner(2 * third + 1), corner(2 * third + 2)])
        path.closeSubpath()
        return path
    }
}

private extension AppTheme {
    /// Each language names them in its own short words, not these translated (Spanish Miel, Musgo,
    /// Mar; Japanese 琥珀, 抹茶, 藍), so that a name fits under its 42-point swatch.
    var name: LocalizedStringKey {
        switch self {
        case .beige: "Honey"
        case .green: "Fern"
        case .blue: "Navy"
        }
    }
}
