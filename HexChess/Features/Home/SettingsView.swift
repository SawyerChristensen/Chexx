import HexChessUI
import SwiftUI

/// The player's preferences: the theme, what the board shows, what the app plays, and whether it
/// says when it is your turn online or the day's puzzle is ready. Grouped rows in the system's own type and switches, so they read like
/// every other settings screen on the device.
///
/// On iPhone and iPad the gear shows them in a pop-up over the menu (`SettingsPopup`). On the Mac
/// they are the app's Settings window (the `Settings` scene in `HexChessApp`), which the gear and
/// ⌘, both open.
struct SettingsView: View {
    @AppStorage(SettingsKey.highlightEnabled.name) private var highlightEnabled = true
    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false
    @AppStorage(SettingsKey.coordinatesEnabled.name) private var coordinatesEnabled = true
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @AppStorage(SettingsKey.soundEffectsEnabled.name) private var soundEffectsEnabled = true
    @AppStorage(SettingsKey.playerTurnNotifEnabled.name) private var playerTurnNotifEnabled = false
    @AppStorage(SettingsKey.dailyPuzzleReminderEnabled.name) private var puzzleReminderEnabled = false
    @AppStorage(SettingsKey.theme.name) private var theme = AppTheme.beige

    @EnvironmentObject private var account: Account

    /// Rows and gaps a little tighter, for a pop-up in half of a partly folded screen
    /// (`SettingsPopup`). iPhone and iPad only.
    var isCompact = false

    var body: some View {
        groups
            .toggleStyle(.switch)
            .onChange(of: playerTurnNotifEnabled) { _, isOn in
                // Off takes this device off the server's list; on puts it back.
                account.syncTurnNotifications()
                // Turning it on asks for the system's permission; refused, it goes back off.
                guard isOn else { return }
                NotificationManager.requestAuthorization { granted in
                    if !granted {
                        playerTurnNotifEnabled = false
                    }
                }
            }
            .onChange(of: puzzleReminderEnabled) { _, isOn in
                Task { await PuzzleReminders.refresh() }
                guard isOn else { return }
                NotificationManager.requestAuthorization { granted in
                    if !granted {
                        puzzleReminderEnabled = false
                    }
                }
            }
            .onAppear {
                // Turned off in the system's Settings since: show them off here too.
                guard playerTurnNotifEnabled || puzzleReminderEnabled else { return }
                NotificationManager.authorizationStatus { status in
                    if status == .denied {
                        playerTurnNotifEnabled = false
                        puzzleReminderEnabled = false
                    }
                }
            }
    }

    #if os(macOS)
    private var groups: some View {
        Form {
            Section {
                themeChoice
            }
            Section {
                legalMoves
                coordinates
                lowMotion
            }
            Section {
                music
                soundEffects
            }
            Section {
                turnNotification
                puzzleReminder
            }
        }
        .formStyle(.grouped)
    }
    #else
    private var groups: some View {
        VStack(spacing: isCompact ? 12 : 20) {
            SettingsGroup {
                row(themeChoice)
            }
            SettingsGroup {
                row(legalMoves)
                RowSeparator()
                row(coordinates)
                RowSeparator()
                row(lowMotion)
            }
            SettingsGroup {
                row(music)
                RowSeparator()
                row(soundEffects)
            }
            SettingsGroup {
                row(turnNotification)
                RowSeparator()
                row(puzzleReminder)
            }
        }
    }

    private func row(_ toggle: some View) -> some View {
        toggle
            .padding(.horizontal, 16)
            .frame(minHeight: isCompact ? 44 : 50)
    }
    #endif

    // MARK: - The settings

    private var themeChoice: some View {
        HStack(spacing: 12) {
            SettingLabel("Theme", systemImage: "paintpalette")
            Spacer(minLength: 0)
            ThemePicker(selection: $theme)
        }
        .padding(.vertical, 6)
    }

    private var legalMoves: some View {
        Toggle(isOn: $highlightEnabled) {
            SettingLabel("Show Legal Moves", systemImage: "hexagon")
        }
        .accessibilityIdentifier(A11y.Settings.highlightToggle)
    }

    private var coordinates: some View {
        Toggle(isOn: $coordinatesEnabled) {
            SettingLabel("Show Coordinates", systemImage: "textformat.abc")
        }
        .accessibilityIdentifier(A11y.Settings.coordinatesToggle)
    }

    private var lowMotion: some View {
        Toggle(isOn: $lowMotionEnabled) {
            SettingLabel("Low Motion", systemImage: "tortoise")
        }
        .accessibilityIdentifier(A11y.Settings.lowMotionToggle)
    }

    private var music: some View {
        Toggle(isOn: $backgroundMusicEnabled) {
            SettingLabel("Background Music", systemImage: "music.note")
        }
        .accessibilityIdentifier(A11y.Settings.backgroundMusicToggle)
    }

    private var soundEffects: some View {
        Toggle(isOn: $soundEffectsEnabled) {
            SettingLabel("Sound Effects", systemImage: "speaker.wave.2")
        }
        .accessibilityIdentifier(A11y.Settings.soundEffectsToggle)
    }

    private var turnNotification: some View {
        Toggle(isOn: $playerTurnNotifEnabled) {
            SettingLabel("Online Turn Notification", systemImage: "bell.badge")
        }
        .accessibilityIdentifier(A11y.Settings.turnNotificationToggle)
    }

    private var puzzleReminder: some View {
        Toggle(isOn: $puzzleReminderEnabled) {
            SettingLabel("Daily Puzzle Reminder", systemImage: "puzzlepiece")
        }
        .accessibilityIdentifier(A11y.Settings.puzzleReminderToggle)
    }
}

/// A setting's name with its symbol in the accent color. The symbols share one width, so the
/// names line up however wide each symbol is.
private struct SettingLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    @Environment(\.appTheme) private var theme

    init(_ title: LocalizedStringKey, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(theme.accent)
                .frame(width: 28)
            Text(title)
        }
    }
}

#if canImport(UIKit)
/// Rows on one rounded card, as a grouped list draws a section.
private struct SettingsGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            Color(.tertiarySystemBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The hairline between two rows of a group, starting where their names do.
private struct RowSeparator: View {
    var body: some View {
        Divider()
            .padding(.leading, 56)
    }
}

/// The settings as the gear shows them on iPhone and iPad: a card in the middle of the screen over
/// the dimmed menu, closed by its × or a tap outside it. On a partly folded iPhone Duo, in the
/// middle of the half after the fold, the right or (held like a laptop) the bottom, where the
/// Play tab has its buttons, so that no row is on the fold. Where the card is too tall for its
/// place, its rows close up (`SettingsView.isCompact`), and should that not do, it scrolls.
/// Folding and unfolding with it open, it glides from one place to the other.
///
/// Presented as a full-screen cover with a clear background and the cover's own slide turned off
/// (see `SettingsButton`), so that the card can fade and settle into place by itself.
struct SettingsPopup: View {
    @Binding var isPresented: Bool
    @State private var isShown = false
    /// A change of where the card goes is the device folding, not the card opening.
    @State private var glidesOnFolding = false

    var body: some View {
        ZStack {
            Color.black
                .opacity(isShown ? 0.3 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)

            GeometryReader { space in
                placed(in: Self.room(in: space))
            }
        }
        .onAppear {
            withAnimation(.snappy(duration: 0.25)) { isShown = true }
        }
        .task {
            // The fold is only known a pass or two after the cover opens, and that looks like the
            // device folding: so the card glides to a new place only from a moment after.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            glidesOnFolding = true
        }
    }

    /// The card in the middle of `room`: as it is if it fits, closed up if that fits, and closed up
    /// in a scroll view if nothing does. A tap outside the card reaches the dimmed screen behind.
    private func placed(in room: CGRect) -> some View {
        ZStack {
            if isShown {
                ViewThatFits(in: .vertical) {
                    card(isCompact: false)
                    card(isCompact: true)
                    ScrollView { card(isCompact: true) }
                        .scrollBounceBehavior(.basedOnSize)
                }
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .frame(width: room.width, height: room.height)
        .position(x: room.midX, y: room.midY)
        .animation(glidesOnFolding ? .smooth : nil, value: room)
        .transaction(value: room) { if !glidesOnFolding { $0.animation = nil } }
    }

    /// Where the card goes in the cover's `space`: all of it, or on a partly folded screen the
    /// half after the fold. The band of the fold keeps clear of it, margins included.
    private static func room(in space: GeometryProxy) -> CGRect {
        let whole = CGRect(origin: .zero, size: space.size)
        guard let band = MenuFold.band(in: space), let fold = MenuFold(band: band, in: space.size)
        else { return whole }
        return fold.isVertical
            ? CGRect(x: band.maxX, y: 0, width: whole.width - band.maxX, height: whole.height)
            : CGRect(x: 0, y: band.maxY, width: whole.width, height: whole.height - band.maxY)
    }

    private func card(isCompact: Bool) -> some View {
        VStack(spacing: isCompact ? 12 : 16) {
            ZStack {
                Text("Settings")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Spacer()
                    closeButton
                }
            }
            SettingsView(isCompact: isCompact)
        }
        // The gear sits in the top bar, whose large accent-colored icon font a presentation
        // inherits. Back to the system's own.
        .font(.body)
        .foregroundStyle(Color.primary)
        .padding(16)
        .frame(maxWidth: 380)
        // The grouped list's grey with white rows in light mode; in dark mode a step lighter than
        // the menu, rows lighter again, so the card stands off the dimmed screen behind it.
        .background(
            Color(.secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 30, y: 10)
        .padding(20)
        .accessibilityAction(.escape, close)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(Color(.tertiarySystemFill), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
        .accessibilityIdentifier(A11y.Settings.close)
    }

    private func close() {
        withAnimation(.snappy(duration: 0.2)) {
            isShown = false
        } completion: {
            var instantly = Transaction()
            instantly.disablesAnimations = true
            withTransaction(instantly) { isPresented = false }
        }
    }
}
#endif
