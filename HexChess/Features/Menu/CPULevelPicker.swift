import HexChessEngine
import HexChessUI
import SwiftUI

/// How hard the CPU plays, under the side picker in the single-player menu. Remembered between
/// games; Medium until chosen. The chosen level looks like the CPU's pieces, the other side to
/// the person's: black while they play white, white while they play black (Sawyer, December
/// 2026), on the side picker's grey track.
struct CPULevelPicker: View {
    /// The side the person takes, `"white"` or `"black"` (`SettingsKey.singlePlayerHumanColor`).
    let personSide: String

    @AppStorage(SettingsKey.cpuLevel.name) private var level = CPULevel.medium.id

    var body: some View {
        MenuOption("CPU Level") {
            MenuPicker(
                selection: $level, options: CPULevel.all.map(\.id),
                look: { _ in personSide == "black" ? .whitePiece : .blackPiece },
                greyTrack: true
            ) { id in
                Text(Self.name(of: CPULevel.all.first { $0.id == id } ?? .medium))
            }
            .accessibilityIdentifier(A11y.Menu.levelPicker)
        }
    }

    static func name(of level: CPULevel) -> LocalizedStringKey {
        switch level {
        case .easy: "Easy"
        case .hard: "Hard"
        case .extraHard: "Extra Hard"
        default: "Medium"
        }
    }
}
