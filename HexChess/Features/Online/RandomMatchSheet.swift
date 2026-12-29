import HexChessUI
import SwiftUI

/// Shown while Random Match looks for an opponent: how long it has looked, what to expect
/// (`MatchOutlook`), and two ways to play at once instead. Few people play yet, so most searches
/// find nobody, and a spinner alone left the player to guess that (Sawyer, December 2026): the
/// sheet says so before they have waited, and never shows a number that is not true.
struct RandomMatchSheet: View {
    /// Nil until the server has said.
    let outlook: MatchOutlook?
    /// Gives up the search for another page of the Play tab.
    let playInstead: (PlayTab.Page) -> Void
    let onCancel: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var began = Date.now
    /// As tall as what is on the sheet; until that is measured, about what it comes to on a phone.
    @State private var height: CGFloat = 430

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        #if os(macOS)
        .frame(width: MenuButtonLabel.width + 48, height: height)
        #endif
        .presentationDetents([.height(height)])
        .fitsItsSheet()
        .presentationDragIndicator(.visible)
        // Not the system's glass, through which the menu's filled button smeared over the words.
        .presentationBackground(MenuBackground.raised(colorScheme))
        .animation(.snappy(duration: 0.3), value: outlook)
        // The page's size and its buttons' ground are not the sheet's.
        .environment(\.menuScale, 1)
        .environment(\.menuIsRaised, true)
    }

    private var content: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                ProgressView()
                    // The words under it say it.
                    .accessibilityHidden(true)
                SearchingWords()
                Text(began, style: .timer)
                    .font(.phone(.subheadline))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            // Its place is kept while the server is asked, so that little moves when it answers.
            ZStack {
                if let outlook {
                    MatchOutlookView(outlook: outlook)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: 60)

            VStack(spacing: 14) {
                Text("Don't want to wait?\nPlay the computer, or invite a friend!")
                    .font(.phone(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                MenuPair {
                    button("Single Player", A11y.Online.searchSinglePlayer) { playInstead(.singlePlayer) }
                    button("Host", A11y.Online.searchHost) { playInstead(.host) }
                }
                button("Cancel", A11y.Online.searchCancel, style: .filled, action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
            .buttonStyle(MenuButtonPressStyle())
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: MenuButtonLabel.width)
        .padding(.horizontal, 24)
        .padding(.top, 32)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
    }

    private func button(
        _ title: LocalizedStringKey, _ identifier: String, style: MenuButtonLabel.Style = .outlined,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            MenuButtonLabel(title, size: .regular, style: style)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(identifier)
    }
}

private extension View {
    /// An iPad's sheet as large as what is on it, where a phone's has its detent: the system's own
    /// size left an empty half under the buttons. Before iOS 18 it keeps that size.
    @ViewBuilder
    func fitsItsSheet() -> some View {
        if #available(iOS 18, macOS 15, *) {
            presentationSizing(.fitted)
        } else {
            self
        }
    }
}

/// "Searching for opponent", then one, two and three dots, over and over; with less motion, all
/// three, still. VoiceOver hears the words alone.
private struct SearchingWords: View {
    @AppStorage(.lowMotionEnabled) private var lowMotion: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = NSLocalizedString("Searching for opponent", comment: "Random matchmaking searching text")
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let dots = lowMotion || reduceMotion ? 3 : Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 4
            Text(Self.line(words, dots: dots))
        }
        .font(.phone(.title2, design: .serif, weight: .semibold))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: words))
    }

    /// All three dots are always there, some of them clear, so that the words stand still.
    private static func line(_ words: String, dots: Int) -> AttributedString {
        var unseen = AttributedString(String(repeating: ".", count: 3 - dots))
        unseen.swiftUI.foregroundColor = .clear
        return AttributedString(words + String(repeating: ".", count: dots)) + unseen
    }
}

/// What the server can tell of the wait: the players today and the usual wait in a card like the
/// profile's (`StatCell`), and, where nobody can say how long it takes, that it may take a while.
private struct MatchOutlookView: View {
    let outlook: MatchOutlook

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            if outlook != MatchOutlook() {
                HStack(spacing: 0) {
                    if let players = outlook.playersToday {
                        StatCell(title: "Players Today") { figure(players.formatted()) }
                    }
                    if outlook.playersToday != nil, outlook.usualWait != nil {
                        Divider()
                            .padding(.vertical, 12)
                    }
                    if let wait = outlook.usualWait {
                        StatCell(title: "Usual Wait") {
                            figure("~" + minutes(wait, width: .abbreviated))
                                .accessibilityLabel(Text(verbatim: minutes(wait, width: .wide)))
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                // The pickers' pale accent: the profile's grey is the sheet's own in dark mode.
                .background(MenuBackground.track(colorScheme, theme), in: ProfileCard.shape)
            }
            if outlook.usualWait == nil {
                Text("Hex Chess is still growing, so finding someone may take a while.")
                    .font(.phone(.body))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Online.searchOutlook)
    }

    private func figure(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.phone(.title3, design: .serif, weight: .bold))
            .monospacedDigit()
    }

    /// "2 min": whole minutes, rounded up, for a guess is no closer than that.
    private func minutes(_ wait: Duration, width: Duration.UnitsFormatStyle.UnitWidth) -> String {
        let minutes = max(1, (Double(wait.components.seconds) / 60).rounded(.up))
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: width))
    }
}
