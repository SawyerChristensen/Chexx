import HexChessUI
import SwiftUI

/// The gear at the top right of the iMessage app's window, as the app has one: the symbol alone in
/// the theme's accent, on no glass and no circle (Sawyer, December 2026).
struct MessagesSettingsButton: View {
    let action: () -> Void

    @Environment(\.appTheme) private var theme

    /// The room it takes presses in, the symbol in its middle.
    static let side: CGFloat = 44
    /// From the window's edge to that room, which leaves the symbol as far in as the name is at
    /// the other end of the row.
    static let margin: CGFloat = 6

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: Self.side, height: Self.side)
                .contentShape(.rect)
        }
        .buttonStyle(MessagesButtonPress())
        .accessibilityLabel(Text("Settings"))
        .accessibilityIdentifier(A11y.Messages.settings)
    }
}

/// The iMessage app's settings: the few of the app's that matter in Messages, on a card over the
/// dimmed window, as the app shows its own. They are the app's settings too
/// (`SharedSetting`), so a theme chosen here is the app's the next time it opens, and one chosen
/// there is this app's.
struct MessagesSettingsCard: View {
    let close: () -> Void

    @AppStorage(.theme) private var theme: AppTheme
    @AppStorage(.highlightEnabled) private var highlightEnabled: Bool
    @AppStorage(.coordinatesEnabled) private var coordinatesEnabled: Bool
    @AppStorage(.soundEffectsEnabled) private var soundEffectsEnabled: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                card
                ScrollView { card }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private var card: some View {
        VStack(spacing: 16) {
            ZStack {
                Text("Settings")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Spacer()
                    closeButton
                }
            }
            group {
                row(themeChoice)
            }
            group {
                row(legalMoves)
                separator
                row(coordinates)
            }
            group {
                row(soundEffects)
            }
        }
        .toggleStyle(.switch)
        .font(.body)
        .foregroundStyle(Color.primary)
        .padding(16)
        .frame(maxWidth: 380)
        // The grouped list's grey with white rows in light mode; in dark mode a step lighter than
        // the page, rows lighter again, so the card stands off the dimmed window behind it.
        .background(
            Color(.secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 30, y: 10)
        .padding(20)
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder
    private var closeButton: some View {
        Group {
            if #available(iOS 26, *) {
                Button(role: .close, action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            } else {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color(.tertiarySystemFill), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityLabel(Text("Close"))
        .accessibilityIdentifier(A11y.Settings.close)
    }

    // MARK: - The settings

    private var themeChoice: some View {
        HStack(spacing: 12) {
            label("Theme", systemImage: "paintpalette")
            Spacer(minLength: 0)
            ThemePicker(selection: $theme)
        }
        .padding(.vertical, 6)
    }

    private var legalMoves: some View {
        Toggle(isOn: $highlightEnabled) {
            label("Show Legal Moves", systemImage: "hexagon")
        }
        .accessibilityIdentifier(A11y.Settings.highlightToggle)
    }

    private var coordinates: some View {
        Toggle(isOn: $coordinatesEnabled) {
            label("Show Coordinates", systemImage: "textformat.abc")
        }
        .accessibilityIdentifier(A11y.Settings.coordinatesToggle)
    }

    private var soundEffects: some View {
        Toggle(isOn: $soundEffectsEnabled) {
            label("Sound Effects", systemImage: "speaker.wave.2")
        }
        .accessibilityIdentifier(A11y.Settings.soundEffectsToggle)
    }

    // MARK: - Rows

    /// Rows on one rounded card, as a grouped list draws a section.
    private func group(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows)
            .background(
                Color(.tertiarySystemBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func row(_ setting: some View) -> some View {
        setting
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
    }

    /// The hairline between two rows of a group, starting where their names do.
    private var separator: some View {
        Divider()
            .padding(.leading, 56)
    }

    /// A setting's name with its symbol in the theme's accent. The symbols share one width, so
    /// the names line up however wide each symbol is.
    private func label(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(theme.accent)
                .frame(width: 28)
            Text(title)
        }
    }
}
