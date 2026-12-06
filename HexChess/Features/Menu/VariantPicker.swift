import HexChessCore
import HexChessUI
import SwiftUI

/// Which game a new one is, in the single-player and Pass & Play menus: Gliński's or another
/// variant, under the caption "Variant". Remembered between games; Gliński's until chosen. Lists
/// `Variant.all`, so a new variant appears here by itself, and nothing shows, caption included,
/// while there is only one.
///
/// Switching is off for now: nothing shows, and every new game is Gliński's. To turn it back on,
/// uncomment the lines here, in `PassAndPlayMenu.offersAChoice`, in `NearbyMatch.playable` and in
/// the tests, and give the move bar of a game its variant's own title (`GameTable` says "Gliński's
/// Variant" of every game).
struct VariantPicker: View {
    // @AppStorage(SettingsKey.variant.name) private var variant = Variant.glinski.id.rawValue

    var body: some View {
        EmptyView()
        // if Variant.all.count > 1 {
        //     MenuOption("Variant") {
        //         MenuPicker(selection: $variant, options: Variant.all.map(\.id.rawValue)) { id in
        //             Text(Variant.withID(Variant.ID(rawValue: id))?.localizedName ?? id)
        //         }
        //         .accessibilityIdentifier(A11y.Menu.variantPicker)
        //     }
        // }
    }

    /// The variant a new game is played in: Gliński's.
    static func chosen(in defaults: UserDefaults) -> Variant {
        .glinski
        // defaults.string(for: .variant).flatMap { Variant.withID(Variant.ID(rawValue: $0)) } ?? .glinski
    }
}
