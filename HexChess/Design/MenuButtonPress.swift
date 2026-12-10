import HexChessUI
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// How the Play tab's buttons answer a press: pressed in a little as the finger goes down, and, as
/// the button goes off, the knock of a piece put down and a tap (`MenuPressFeedback`). The system's
/// own style fades the button nearly away, which left a filled button white for a moment before its
/// page turned.
///
/// A `PrimitiveButtonStyle`, because only one of those hears the button go off, whatever it is: a
/// `Button`, a `NavigationLink` (Pass & Play, New Game) or a `ShareLink` (Host's code). It shows the
/// press on a button of its own inside, which wears `PressedIn`.
struct MenuButtonPressStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuButtonPress(configuration: configuration)
    }
}

private struct MenuButtonPress: View {
    let configuration: PrimitiveButtonStyleConfiguration

    @Environment(\.menuPressFeedback) private var feedback

    var body: some View {
        Button(role: configuration.role) {
            feedback?.play()
            configuration.trigger()
        } label: {
            configuration.label
        }
        .buttonStyle(PressedIn())
    }
}

/// A button pressed in a little while the finger is on it. Pocket Poker's buttons ready the
/// Taptic Engine then, so that the tap comes the moment the button goes off.
private struct PressedIn: ButtonStyle {
    @Environment(\.menuPressFeedback) private var feedback

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                if isPressed { feedback?.warmUp() }
            }
    }
}

/// What a press of one of the menu's buttons sounds and feels like: the knock of a piece put down
/// (the board's move sound, quiet with Settings ▸ Sound Effects off) and a medium tap, as Pocket
/// Poker's menu buttons give. No tap on the Mac, where the click is felt already, nor on an iPad,
/// which has nothing to tap with.
///
/// One for the app, from `AppComposition`, playing on the app's `SoundEffects`.
final class MenuPressFeedback {
    private let sounds: SoundEffects
    /// Where Settings ▸ Sound Effects is kept.
    private let settings: UserDefaults
    #if os(iOS)
    private let tap = UIImpactFeedbackGenerator(style: .medium)
    #endif

    init(sounds: SoundEffects, settings: UserDefaults = .appGroup) {
        self.sounds = sounds
        self.settings = settings
    }

    /// A finger went down on a button.
    func warmUp() {
        #if os(iOS)
        tap.prepare()
        #endif
    }

    /// The button went off.
    func play() {
        #if os(iOS)
        tap.impactOccurred()
        #endif
        // Read each time, so turning sounds off takes effect at once. On by default, as the
        // settings switch shows it.
        guard settings.isOn(.soundEffectsEnabled) else { return }
        sounds.play(.move)
    }
}

extension EnvironmentValues {
    /// The knock and tap of the menu's buttons. Without one (a preview) they are silent.
    @Entry var menuPressFeedback: MenuPressFeedback? = nil
}
