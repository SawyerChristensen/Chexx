//
//  LeaderboardView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/22/26.
//

import HexChessUI
import SwiftUI

/// The best-rated players, best first: the top three on a podium, everyone else in one card below
/// it. The player's own place says so, and while it is out of sight it stays pinned along the
/// bottom, where a tap scrolls to it.
struct LeaderboardView: View {
    /// The leaderboard's symbol, on the main menu's button.
    static let symbol = "trophy.fill"

    /// The widest the podium and the list get, on an iPad or a wide Mac window.
    private static let width: CGFloat = 560

    @Environment(OnlineLobby.self) private var lobby
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var board: Board = .loading
    /// Whether the player's own place, on the podium or in the list, is in sight.
    @State private var ownPlaceIsVisible = true
    #if !os(macOS)
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    #endif

    private enum Board: Equatable {
        case loading
        case loaded([LeaderboardEntry])
        case failed
    }

    var body: some View {
        #if os(macOS)
        page
            .frame(minWidth: 440, idealWidth: 520, minHeight: 600, idealHeight: 760)
        #else
        // As on the tabs (`HomeTopBar`), the bar is the navigation bar, so the system places the
        // close button where the tabs have the settings: at the top right, or on an iPhone Duo
        // closed or open like a book, in the column beside the screen's edge, under the clock.
        NavigationStack {
            page
                .toolbar { toolbarItems }
                .navigationBarTitleDisplayMode(.inline)
                .readsVerticalBar($hasVerticalBar)
        }
        #endif
    }

    /// The title and the standings: across the screen, or on an iPhone Duo open like a book, on the
    /// page after the fold, leaving the one before it empty rather than running across the fold.
    private var page: some View {
        GeometryReader { space in
            let fold = MenuFold.band(in: space).flatMap { MenuFold(band: $0, in: space.size) }
            HStack(spacing: 0) {
                if let fold, fold.isVertical {
                    Color.clear
                        .frame(width: fold.band.maxX)
                }
                VStack(spacing: 0) {
                    header
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            // Folding and unfolding: from one place to the other.
            .animation(.smooth, value: fold)
        }
        .background { MenuBackground().ignoresSafeArea() }
        // The cover opens from the top bar, whose large accent-coloured icon font a presentation
        // inherits. Back to the system's own.
        .font(.phone(.body))
        .foregroundStyle(Color.primary)
        .wideScreenTextBump()
        .task { await load() }
    }

    // MARK: - Header

    /// On the Mac a row of its own: the title where every tab had its own, and the close button
    /// where the settings are. On iPhone and iPad both are in the navigation bar, but for the
    /// title where the bar runs down the side of the screen, which has no room for it: there it
    /// heads the page.
    @ViewBuilder
    private var header: some View {
        #if os(macOS)
        HStack(spacing: 16) {
            title
            Spacer(minLength: 0)
            closeButton
        }
        .frame(height: 44)
        .padding(.horizontal, TopBarRow.sideMargin)
        .padding(.top, 8)
        #else
        if hasVerticalBar {
            title
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
        }
        #endif
    }

    private var title: some View {
        TopBarTitle("Leaderboard")
            .accessibilityAddTraits(.isHeader)
    }

    #if !os(macOS)
    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        if !hasVerticalBar {
            // At its own width: the bar would squeeze it to its first letters. Beside the glass,
            // level with the close button and as far in from its side as that is from the other.
            TopBarItem(placement: .topBarLeading, isLowered: !barHasGlass) {
                title.fixedSize().topBarEdge(.leading, if: !barHasGlass)
            }
        }
        if barHasGlass {
            TopBarItem(placement: .topBarTrailing, isInGlass: true) { closeButton }
        } else {
            TopBarItem(placement: .topBarTrailing) { closeButton.topBarEdge(.trailing) }
        }
    }

    /// iOS 26 and later draw the bar's buttons in Liquid Glass.
    private var barHasGlass: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }
    #endif

    /// Where the settings button is, which it stands in for: on iOS 26 and later the system's own
    /// close button, which the bar draws round in its glass; otherwise a `CircleCloseButton`.
    private var closeButton: some View {
        Group {
            #if os(macOS)
            CircleCloseButton { dismiss() }
            #else
            if #available(iOS 26, *) {
                Button(role: .close) { dismiss() }
            } else {
                CircleCloseButton { dismiss() }
            }
            #endif
        }
        .keyboardShortcut(.cancelAction)
        .crossPlatformHoverEffect()
        .accessibilityLabel("Close")
        .accessibilityIdentifier(A11y.Leaderboard.close)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch board {
        case .loading:
            // The shape of the board, greyed out, until the real one arrives.
            standings(LeaderboardEntry.placeholders)
                .redacted(reason: .placeholder)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .failed:
            message("Couldn't load the leaderboard.", symbol: "wifi.exclamationmark") {
                Button {
                    Task { await load() }
                } label: {
                    MenuButtonLabel("Try again", size: .regular, style: .outlined)
                        .frame(width: 220)
                }
                .buttonStyle(.plain)
                .crossPlatformHoverEffect()
            }
        case .loaded(let entries) where entries.isEmpty:
            message("No one is on the leaderboard yet.", symbol: Self.symbol) { EmptyView() }
        case .loaded(let entries):
            standings(entries)
        }
    }

    private func standings(_ entries: [LeaderboardEntry]) -> some View {
        let playerID = lobby.playerID
        let ownRank = entries.firstIndex { $0.id == playerID }.map { $0 + 1 }
        return ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 28) {
                    LeaderboardPodium(
                        entries: Array(entries.prefix(3)), playerID: playerID,
                        ownPlaceIsVisible: $ownPlaceIsVisible)
                    if entries.count > 3 {
                        LeaderboardList(
                            entries: entries, playerID: playerID, ownPlaceIsVisible: $ownPlaceIsVisible)
                    }
                }
                .frame(maxWidth: Self.width)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            // What scrolls up under the title fades out rather than stopping at a line: into the
            // bar's glass by the system's soft edge, otherwise under a fade of the page's own.
            .softTopEdge()
            .overlay(alignment: .top) {
                if drawsOwnFade {
                    LinearGradient(
                        colors: [MenuBackground.color(colorScheme), MenuBackground.color(colorScheme).opacity(0)],
                        startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
                    .allowsHitTesting(false)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let ownRank, !ownPlaceIsVisible {
                    pinnedOwnPlace(rank: ownRank, entry: entries[ownRank - 1], scroller: scroller)
                }
            }
            .animation(.snappy(duration: 0.25), value: ownPlaceIsVisible)
        }
    }

    /// Not where the list scrolls under a bar of glass, where the strip would cut across it.
    private var drawsOwnFade: Bool {
        #if os(macOS)
        true
        #else
        hasVerticalBar || !barHasGlass
        #endif
    }

    /// The player's own row, in the menu's outlined button shape, over the bottom of the list.
    private func pinnedOwnPlace(rank: Int, entry: LeaderboardEntry, scroller: ScrollViewProxy) -> some View {
        Button {
            withAnimation(.snappy) { scroller.scrollTo(entry.id, anchor: .center) }
        } label: {
            LeaderboardRow(rank: rank, entry: entry, isYou: true)
                // Clear of the pointed ends.
                .padding(.horizontal, 10)
                .background {
                    HexagonEdgeRectangleShape()
                        .fill(MenuBackground.color(colorScheme))
                        .overlay(HexagonEdgeRectangleShape().stroke(theme.accent, lineWidth: 2).padding(1))
                        // Fainter than it was (Sawyer, December 2026: button shadows were too dark).
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.06), radius: 8, y: 2)
                }
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Leaderboard.ownPlace)
        .frame(maxWidth: Self.width)
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        // The list fades out under it rather than stopping at a line.
        .background {
            LinearGradient(
                stops: [
                    .init(color: MenuBackground.color(colorScheme).opacity(0), location: 0),
                    .init(color: MenuBackground.color(colorScheme), location: 0.45),
                ],
                startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .bottom)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func message(
        _ text: LocalizedStringKey, symbol: String, @ViewBuilder action: () -> some View
    ) -> some View {
        VStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .medium))
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)
            Text(text)
                .font(.phone(.title3, design: .serif))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .takesVoiceOverFocus()
            action()
        }
        .padding(32)
        .padding(.bottom, 60)
    }

    private func load() async {
        if board == .failed { board = .loading }
        do {
            let entries = try await lobby.leaderboard()
            withAnimation(.smooth) { board = .loaded(entries) }
            // The rows were not there for VoiceOver a moment ago.
            AccessibilityNotification.LayoutChanged().post()
        } catch {
            print("Error loading leaderboard: \(error.localizedDescription)")
            withAnimation(.smooth) { board = .failed }
        }
    }
}

extension LeaderboardEntry {
    /// Stand-ins, drawn greyed out while the real board loads.
    static let placeholders: [LeaderboardEntry] = (0..<12).map { index in
        LeaderboardEntry(
            id: "placeholder\(index)", name: String(repeating: "W", count: 5 + index * 7 % 6), country: "",
            elo: 1000, photo: nil)
    }
}

extension View {
    /// Keeps `isVisible`, when given, saying whether most of this view is inside the scroll view
    /// that holds it.
    func tracksVisibility(_ isVisible: Binding<Bool>?) -> some View {
        modifier(VisibilityTracking(isVisible: isVisible))
    }
}

private struct VisibilityTracking: ViewModifier {
    let isVisible: Binding<Bool>?

    func body(content: Content) -> some View {
        if let isVisible {
            content.onGeometryChange(for: Bool.self) { proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return true }
                let shown = viewport.intersection(CGRect(origin: .zero, size: proxy.size))
                return !shown.isNull && shown.height >= proxy.size.height / 2
            } action: { visible in
                isVisible.wrappedValue = visible
            }
        } else {
            content
        }
    }
}
