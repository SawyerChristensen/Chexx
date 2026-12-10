import HexChessUI
import SwiftUI

/// SharePlay's page, while the FaceTime call's game waits for the other player: the main menu's
/// Single Player turns into what it is waiting for, and the board opens by itself as soon as they
/// are in (`HomeView`). Back leaves the call's game; the call goes on. Should the game end first,
/// or never start, the page goes back by itself.
struct SharePlayMenu: View {
    /// To the main menu (`PlayTab`).
    let back: () -> Void

    @Environment(SharePlayLobby.self) private var sharePlay

    var body: some View {
        MenuButtonStack {
            status
                .accessibilityIdentifier(A11y.SharePlay.status)
                .morphs(as: .featured)

            MenuPair {
                MenuBackButton(action: back)
            }
        }
        .task(id: sharePlay.isIdle) {
            guard sharePlay.isIdle else { return }
            // Once the page has finished turning in: a way back taken before that would be lost.
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { back() }
        }
    }

    @ViewBuilder
    private var status: some View {
        if sharePlay.match?.isFull == true {
            MenuStatusFace(title: "Game in Progress", caption: "Both seats are taken", isBusy: false)
        } else if sharePlay.isStarting || sharePlay.startedHere {
            MenuStatusFace(title: "Waiting for opponent", caption: "Ask them to join on FaceTime")
        } else {
            MenuStatusFace(title: "Waiting for opponent", caption: "Joining the game")
        }
    }
}

/// The main menu's SharePlay, there only on a FaceTime call, with a light running back and forth
/// across it as along Pocket Poker's: the call is the reason to press it.
struct SharePlayButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MenuButtonLabel("SharePlay", systemImage: "shareplay", size: .regular, style: .outlined)
                .overlay { Glimmer() }
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Menu.sharePlay)
    }
}

/// A soft band of the theme's accent crossing a button's face and back, a breath at either end.
/// Not with Reduce Motion, Low Motion or Low Power Mode.
private struct Glimmer: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(.lowMotionEnabled) private var lowMotion: Bool
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// The band is off the button to the right, rather than off it to the left.
    @State private var isAcross = false

    var body: some View {
        // On a view that is always there, so that Low Power Mode is heard going off as well.
        Color.clear
            .overlay {
                if !reduceMotion && !lowMotion && !isLowPower { band }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .readsLowPowerMode($isLowPower)
    }

    private var band: some View {
        GeometryReader { button in
            let band = button.size.width * 0.5
            LinearGradient(
                colors: [.clear, theme.accent.opacity(0.3), .clear], startPoint: .leading,
                endPoint: .trailing)
                .frame(width: band)
                .offset(x: isAcross ? button.size.width : -band)
        }
        .clipShape(HexagonEdgeRectangleShape())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).delay(0.35).repeatForever(autoreverses: true)) {
                isAcross = true
            }
        }
        .onDisappear { isAcross = false }
    }
}
