import HexChessCore
import HexChessUI
import SwiftUI

/// Which game a new one is, in the single-player and Pass & Play menus: Gliński's or another
/// variant, under the caption "Variant". Remembered between games; Gliński's until chosen. Lists
/// `Variant.all`, so a new variant appears here by itself, and nothing shows, caption included,
/// while there is only one.
struct VariantPicker: View {
    @AppStorage(SettingsKey.variant.name) private var variant = Variant.glinski.id.rawValue

    var body: some View {
        if Variant.all.count > 1 {
            MenuOption("Variant") {
                Picker("Variant", selection: $variant) {
                    ForEach(Variant.all) { Text($0.localizedName).tag($0.id.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier(A11y.Menu.variantPicker)
            }
        }
    }

    /// The variant a new game is played in: the one last chosen here, or Gliński's.
    static func chosen(in defaults: UserDefaults) -> Variant {
        defaults.string(for: .variant).flatMap { Variant.withID(Variant.ID(rawValue: $0)) } ?? .glinski
    }
}
