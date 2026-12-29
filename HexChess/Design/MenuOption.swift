import SwiftUI

/// One choice in a submenu: a small caption over its control, as wide as the menu's buttons. The
/// caption is the control's name to VoiceOver, said as it comes to one of its options.
struct MenuOption<Control: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 6 * scale) {
            Text(title)
                .font(.system(size: 18 * scale, weight: .medium, design: .serif))
                .foregroundStyle(.secondary)
                // Said with the control, which it names.
                .accessibilityHidden(true)
            control
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(title))
        }
    }
}
