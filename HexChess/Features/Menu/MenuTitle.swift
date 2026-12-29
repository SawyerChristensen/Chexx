import HexChessUI
import SwiftUI

/// The title under the king, which names the page: "Hex Chess" on the main menu, and on a submenu
/// the words on the button that opened it, "Single Player" or "Host" (Sawyer, December 2026). Once
/// Host has made a game, the game's code is there in Host's place, for the friend to type in
/// (`HostMenu`). As a page turns into the next (`PlayTab`), the old name's letters blur away one
/// after another from the first, and the new name's blur in after them: rising into place going
/// away from the main menu, as the old name rises out of it, and dropping into place coming back.
/// Host turns into the code in the same way, rising.
///
/// The title breathes, slowly growing and shrinking, on every page and through every turn. The
/// breath is the scale of the stack of names, and a turn is drawn inside each name
/// (`MenuTitleTurn`), so the two never animate one value and the breath goes on unbroken. It
/// holds still, at its own size, with Reduce Motion, Low Motion or Low Power Mode on (Sawyer,
/// December 2026), and stops while the title is off screen: another tab, or a game in the menu's
/// place. A breath drawn redraws the window at the screen's rate, about 13% of a core on a Mac,
/// and one off screen went on doing so for nothing.
///
/// Both names are on screen, and live, for the whole turn, as the pages are, and the old one is
/// dropped when the turn is done. The stack is as tall as the shown name and as wide as the widest
/// page's name: where the logo stands beside the buttons, they do not move over as the name gets
/// longer or shorter.
struct MenuTitle: View {
    /// The pages on screen: the page, and while it comes in, the one it replaces.
    let pages: [PlayTab.Page]
    /// The page named, whose name the layout is sized to.
    let shown: PlayTab.Page
    /// The code of the game Host made, which names Host's page once there is one.
    let code: String?
    let arrangement: MenuArrangement
    /// The page turning in is further from the main menu than the one it replaces.
    let goesDeeper: Bool

    @Environment(\.menuScale) private var scale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    // Here, not in the header: the repeatForever animation's implicit transaction then only ever
    // re-renders the title, not all of PlayTab's body.
    @State private var breath: CGFloat = 0.98
    @State private var isOnScreen = false
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// The code has taken Host's place. A moment after the code comes, so that its name is first
    /// drawn out of sight and then turns in, as a page's name does.
    @State private var showsCode = false
    /// VoiceOver goes to the new page's name as a page turns: the button it was on is gone, and it
    /// would otherwise be anywhere. The page's options and buttons follow the name.
    @AccessibilityFocusState private var spokenName: Name?

    /// What the title can say: a page's name, or the code of the game Host made.
    private enum Name: Hashable {
        case page(PlayTab.Page)
        case code(String)

        var isCode: Bool {
            if case .code = self { true } else { false }
        }
    }

    var body: some View {
        MenuTitleStack {
            // Every page's name, out of sight, for the width.
            ForEach(PlayTab.Page.allCases, id: \.self) { page in
                name(.page(page))
                    .hidden()
                    .accessibilityHidden(true)
                    .layoutValue(key: SizesMenuPage.self, value: false)
            }
            ForEach(names, id: \.self) { name in
                let isShown = name == shownName
                self.name(name)
                    .modifier(MenuTitleTurn(
                        isShown: isShown, lift: lift(of: name, isShown: isShown), blur: fontSize(of: name) / 5))
                    .accessibilityHidden(!isShown)
                    .accessibilityFocused($spokenName, equals: name)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(name.isCode ? A11y.Online.code : A11y.Menu.title)
                    .layoutValue(key: SizesMenuPage.self, value: isShown)
            }
        }
        .scaleEffect(breath)
        .onAppear {
            isOnScreen = true
            if isStill { settle(animated: false) } else { breathe() }
        }
        .onDisappear {
            isOnScreen = false
            // Stopped, at the foot of a breath, where the next starts.
            var stop = Transaction(animation: nil)
            stop.disablesAnimations = true
            withTransaction(stop) { breath = 0.98 }
        }
        .onChange(of: isStill) {
            if isStill {
                // At once where motion is unwanted; gently in Low Power Mode.
                settle(animated: !reduceMotion && !lowMotionEnabled)
            } else if isOnScreen {
                breatheAgain()
            }
        }
        .readsLowPowerMode($isLowPower)
        .task(id: code) { showsCode = code != nil }
        .onChange(of: shown) {
            Task {
                try? await Task.sleep(for: voiceOverSettling)
                spokenName = shownName
            }
        }
    }

    /// Held still: with Reduce Motion, Low Motion or Low Power Mode on.
    private var isStill: Bool { reduceMotion || lowMotionEnabled || isLowPower }

    /// In and out for good, from the foot of a breath.
    private func breathe() {
        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
            breath = 1.02
        }
    }

    /// From still, on screen: down to the foot of a breath at the breath's own pace, and from
    /// there in and out again.
    private func breatheAgain() {
        withAnimation(.easeInOut(duration: 1)) {
            breath = 0.98
        } completion: {
            guard isOnScreen, !isStill else { return }
            breathe()
        }
    }

    /// Still, at its own size.
    private func settle(animated: Bool) {
        withAnimation(animated ? .easeInOut(duration: 1) : nil) {
            breath = 1
        }
    }

    /// On screen: each page's name, and Host's code while Host's page is.
    private var names: [Name] {
        let code = pages.contains(.host) ? code.map { [Name.code($0)] } : nil
        return pages.map(Name.page) + (code ?? [])
    }

    /// The name shown, which the layout is sized to.
    private var shownName: Name {
        if shown == .host, showsCode, let code { .code(code) } else { .page(shown) }
    }

    private func name(_ name: Name) -> some View {
        text(of: name)
            .font(.system(size: fontSize(of: name), weight: .semibold, design: .serif))
            .foregroundStyle(colorScheme == .dark ? Color.white : .black)
            .multilineTextAlignment(.center)
    }

    private func text(of name: Name) -> Text {
        switch name {
        case .page(let page):
            Text(page.title)
        case .code(let code):
            // Spaced a little, and read out a letter at a time, so that it reads as a code.
            Text(verbatim: code)
                .tracking(fontSize(of: name) * 0.08)
                .speechSpellsOutCharacters()
        }
    }

    /// Smaller over the single-player page, as the king is (`logoIsFull(in:)`).
    private func fontSize(of name: Name) -> CGFloat {
        let page = switch name {
        case .page(let page): page
        case .code: PlayTab.Page.host
        }
        return (page.logoIsFull(in: arrangement) ? 40 : 30) * scale
    }

    /// Where a letter of `name` is while out of sight, below its place (positive) or above. Going
    /// deeper, the new name rises from below and the old one rises away; coming back, both drop.
    /// Host is never left deeper, so the code rises in over it. With Reduce Motion the letters only
    /// blur.
    private func lift(of name: Name, isShown: Bool) -> CGFloat {
        guard !reduceMotion else { return 0 }
        return fontSize(of: name) * 0.3 * (isShown == goesDeeper ? 1 : -1)
    }
}

extension PlayTab.Page {
    /// What the page is called at its top: the words on the button that opens it.
    var title: LocalizedStringKey {
        switch self {
        case .main: "Hex Chess"
        case .singlePlayer: "Single Player"
        case .passAndPlay: "Pass & Play"
        case .online: "Online"
        case .host: "Host"
        case .join: "Join"
        case .sharePlay: "SharePlay"
        }
    }

    /// How many pages away from the main menu.
    var depth: Int {
        switch self {
        case .main: 0
        case .singlePlayer, .passAndPlay, .online, .sharePlay: 1
        case .host, .join: 2
        }
    }
}

/// One name coming or going as a page turns: its letters, one after another from the first, fade
/// and blur in as they settle into place, or lift off as they blur and fade out.
private struct MenuTitleTurn: ViewModifier {
    let isShown: Bool
    /// How far from its place a letter is while out of sight; see `MenuTitle.lift(of:isShown:)`.
    let lift: CGFloat
    /// How blurred a letter is while out of sight.
    let blur: CGFloat

    func body(content: Content) -> some View {
        // Paced by the name, not by the turn: the old name is gone before the turn is done and
        // drops it, and the new one starts a moment after and takes a little longer.
        let pace = isShown ? Animation.linear(duration: 0.32).delay(0.04) : .linear(duration: 0.2)
        if #available(iOS 18, macOS 15, *) {
            content.animation(pace) {
                $0.textRenderer(MenuTitleLetters(progress: isShown ? 1 : 0, isComing: isShown, lift: lift, blur: blur))
            }
        } else {
            // Without a text renderer the name comes and goes whole.
            content.animation(pace) {
                $0.opacity(isShown ? 1 : 0).blur(radius: isShown ? 0 : blur)
            }
        }
    }
}

/// Draws a name's letters each on its own part of the way, from out of sight (`progress` 0) to in
/// place (1): a letter's part starts later the further on the letter is (`stagger`), so the first
/// letter comes in first and, the name going, goes first.
@available(iOS 18, macOS 15, *)
nonisolated private struct MenuTitleLetters: TextRenderer {
    var progress: Double
    let isComing: Bool
    let lift: CGFloat
    let blur: CGFloat

    /// How much of the way the letters' starts are spread over; each letter takes the rest.
    private static let stagger = 0.5

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        guard progress < 1 else {
            for line in layout { context.draw(line) }
            return
        }
        let letters = layout.flatMap { $0 }.flatMap { $0 }
        let last = Double(max(letters.count - 1, 1))
        for (index, letter) in letters.enumerated() {
            let order = Double(isComing ? index : letters.count - 1 - index) / last
            let own = min(max((progress - order * Self.stagger) / (1 - Self.stagger), 0), 1)
            guard own > 0 else { continue }
            // Easing into place coming in; lifting off slowly, then faster, going.
            let away = 1 - own
            var letterContext = context
            letterContext.opacity = own
            letterContext.translateBy(x: 0, y: lift * away * away)
            letterContext.addFilter(.blur(radius: blur * away))
            letterContext.draw(letter, options: .disablesSubpixelQuantization)
        }
    }
}

/// The names over one another, centred: as tall as the shown one (`SizesMenuPage`), and as wide as
/// the widest.
nonisolated private struct MenuTitleStack: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.reduce(CGSize.zero) { size, subview in
            let fit = subview.sizeThatFits(proposal)
            let height = subview[SizesMenuPage.self] ? fit.height : 0
            return CGSize(width: max(size.width, fit.width), height: max(size.height, height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: proposal)
        }
    }
}
