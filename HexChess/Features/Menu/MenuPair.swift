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
/// One alone, as Back is on a page with nothing to resume, keeps that width, in the middle.
struct MenuPair<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.menuScale) private var scale

    var body: some View {
        PairLayout(spacing: 12 * scale, idealWidth: MenuButtonLabel.width * scale) {
            content
        }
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
            only.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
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
/// Play: in reach of a thumb, unlike the top of the screen. Escape presses it on a Mac or an iPad
/// with a keyboard. On the Online page, where Host has that place, it stands in a row of its own
/// and turns into nothing (`slot` nil).
struct MenuBackButton: View {
    var slot: MenuSlot? = .leading
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MenuButtonLabel("Back", systemImage: "chevron.backward", size: .regular, style: .outlined)
        }
        .crossPlatformHoverEffect()
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier(A11y.Menu.pageBack)
        .morphs(as: slot)
    }
}
