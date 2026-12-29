import SwiftUI

/// The king and, under it, the page's name (`MenuTitle`): full size, but smaller over the
/// single-player page.
struct MenuHeader: View {
    /// The pages on screen: the page, and while it comes in, the one it replaces.
    let pages: [PlayTab.Page]
    /// The page the layout is sized to, whose name is shown.
    let shown: PlayTab.Page
    /// The code of the game Host made, which then names Host's page.
    let code: String?
    let arrangement: MenuArrangement
    /// The page turning in is further from the main menu than the one it replaces.
    let goesDeeper: Bool

    @Environment(\.menuScale) private var scale
    @Environment(LaunchHandoff.self) private var launch: LaunchHandoff?

    var body: some View {
        let isFull = shown.logoIsFull(in: arrangement)
        VStack(spacing: (isFull ? 10 : 4) * scale) {
            // The white king, filled white and outlined in black. In dark mode the asset's dark
            // variant adds a white outline round that, so the king stands out from the page
            // (Sawyer, December 2026); wherever the king logo is shown it comes from this asset.
            Image("white_king_logo")
                .resizable()
                .scaledToFit()
                .frame(height: (isFull ? 136 : 72) * scale)
                // The name under it says what this is.
                .accessibilityHidden(true)
                // As the app opens, the launch screen's king flies here and becomes the logo
                // (`LaunchCurtain`): until it lands, the logo is its to take the place of.
                .opacity(launch?.hidesLogo == true ? 0 : 1)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    if let launch, launch.isCovering { launch.logoFrame = frame }
                }
            MenuTitle(pages: pages, shown: shown, code: code, arrangement: arrangement, goesDeeper: goesDeeper)
        }
    }
}

extension PlayTab.Page {
    /// The logo is full size over the page: on every page but single player, whose three pickers
    /// leave no room for it, unless it is beside them or has half a folded screen to itself.
    func logoIsFull(in arrangement: MenuArrangement) -> Bool {
        self != .singlePlayer || arrangement != .stacked
    }
}
