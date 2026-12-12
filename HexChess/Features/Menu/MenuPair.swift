import HexChessUI
import SwiftUI

/// A Play page's buttons in the main menu's arrangement: the featured button, then pairs under it,
/// the same gap apart on every page so the buttons turn into one another in place (`MenuMorph`).
struct MenuButtonStack<Content: View>: View {
    @ViewBuilder let content: Content

    /// Between the featured button and the pair under it, and between pairs.
    static var rowGap: CGFloat { 30 }

    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: Self.rowGap * scale) {
            content
        }
    }
}

/// Two buttons side by side, each half the width, as Pass & Play and Online are on the main menu.
/// One alone, as Resume is on a page without a Back of its own, keeps that width, in the middle,
/// unless its words need more: then it is as wide as they are at full size, up to the whole row
/// (Sawyer, December 2026: iMessage Game shrank to fit half a phone). Turning into it, a button
/// glides out to that width (`MenuMorph`). A row a page empties for a while, as Join's does
/// looking nearby, keeps its height, so nothing else moves; a page with nothing at all for a row
/// leaves it out.
struct MenuPair<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.menuScale) private var scale

    var body: some View {
        PairLayout(spacing: 12 * scale, idealWidth: MenuButtonLabel.width * scale) {
            content
        }
        .frame(minHeight: MenuButtonLabel.height * scale)
    }
}

private struct PairLayout: Layout {
    let spacing: CGFloat
    let idealWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? idealWidth
        let half = ProposedViewSize(width: halfWidth(of: width), height: proposal.height)
        let height = subviews.map { $0.sizeThatFits(half).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let half = halfWidth(of: bounds.width)
        let proposal = ProposedViewSize(width: half, height: bounds.height)
        if subviews.count == 1, let only = subviews.first {
            // A button's words at full size, with its ends: its width offered nothing.
            let words = only.sizeThatFits(ProposedViewSize(width: nil, height: bounds.height)).width
            let width = min(bounds.width, max(half, words.rounded(.up)))
            only.place(
                at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                proposal: ProposedViewSize(width: width, height: bounds.height))
            return
        }
        for (index, subview) in subviews.prefix(2).enumerated() {
            let x = bounds.minX + CGFloat(index) * (half + spacing)
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: proposal)
        }
    }

    private func halfWidth(of width: CGFloat) -> CGFloat {
        max(0, (width - spacing) / 2)
    }
}

/// Back, at the left of the pair under a page's featured button, where the main menu has Pass &
/// Play: in reach of a thumb, unlike the column down the side of an iPhone Duo, or the top of its
/// tall screen. On the Online page, where Host has that place, it stands in a row of its own and
/// turns into nothing (`slot` nil). Only where the system has moved the top bar's chevron from the
/// top left (`menuHasPageBack`): elsewhere this is nothing, and the chevron is the way back
/// (`MenuCornerButton`). Escape presses it on a keyboard.
struct MenuBackButton: View {
    var slot: MenuSlot? = .leading
    let action: () -> Void

    @Environment(\.menuHasPageBack) private var isShown

    var body: some View {
        if isShown {
            Button(action: action) {
                MenuButtonLabel("Back", systemImage: "chevron.backward", size: .regular, style: .outlined)
            }
            .crossPlatformHoverEffect()
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier(A11y.Menu.pageBack)
            .morphs(as: slot)
        }
    }
}

extension EnvironmentValues {
    /// The Play tab's submenus have a Back of their own (`MenuBackButton`): where the top bar's
    /// chevron is not at the top left, on an iPhone Duo. `PlayTab` sets it.
    @Entry var menuHasPageBack = false
}
