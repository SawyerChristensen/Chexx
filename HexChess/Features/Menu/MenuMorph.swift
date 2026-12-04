import SwiftUI

/// The Play tab's pages turn into one another rather than one fading out and the next fading in.
/// Each button with a counterpart on the next page becomes it: Single Player becomes the single-
/// player page's New Game, Pass & Play the Pass & Play page's, and the Online page, which has the
/// main menu's shape, turns all three into its own where they stand (Random Match, Create Game,
/// Join Game). The logo shrinks and grows on its own, being the same view on every page.
///
/// A button marks itself with `morphs(as:)`, naming the main menu button it is or stands for;
/// anything else on a page is marked `fadesAsPageLeaves()`. Opening a page (`PlayTab`), first
/// whatever has no counterpart on the next page fades out (`menuLeaving`), so the buttons move
/// across a clear page; then the next page fades in over the old one, its buttons growing out of
/// their counterparts, while the old page stays as it is beneath (`AnyTransition.menuPage`), so a
/// button never shows half its fill on the way.
extension View {
    /// Marks this as the button that is, or stands for, the main menu's `button` (see the
    /// extension's comment); `nil` marks nothing, and fades like the rest of the page.
    func morphs(as button: PlayTab.Page?) -> some View {
        modifier(MenuMorph(button: button))
    }

    /// Fades out as the page leaves, ahead of the buttons that turn into the next page's.
    func fadesAsPageLeaves() -> some View {
        modifier(MenuMorph(button: nil))
    }
}

extension EnvironmentValues {
    /// Where the Play tab's buttons find their counterparts; `PlayTab` sets it. See `morphs(as:)`.
    @Entry var menuMorphs: Namespace.ID? = nil
    /// While a page fades out ahead of the next: the main menu buttons whose stand-ins stay, having
    /// counterparts on the next page. Nil otherwise.
    @Entry var menuLeaving: Set<PlayTab.Page>? = nil
}

extension AnyTransition {
    /// How a Play page comes and goes: in by fading in, over the page it replaces; out by staying
    /// as it is beneath until the new one has come in. The opacity a hair under full is what keeps
    /// the old page on screen for the length of the animation: a removal that changes nothing
    /// would take it away at once.
    static var menuPage: AnyTransition {
        .asymmetric(
            insertion: .opacity,
            removal: .modifier(active: Opacity(value: 0.999), identity: Opacity(value: 1)))
    }
}

private struct Opacity: ViewModifier {
    let value: Double

    func body(content: Content) -> some View {
        content.opacity(value)
    }
}

private struct MenuMorph: ViewModifier {
    let button: PlayTab.Page?

    @Environment(\.menuMorphs) private var namespace
    @Environment(\.menuLeaving) private var leaving

    func body(content: Content) -> some View {
        Group {
            if let namespace, let button {
                content.matchedGeometryEffect(id: button, in: namespace)
            } else {
                content
            }
        }
        .opacity(staysVisible ? 1 : 0)
    }

    private var staysVisible: Bool {
        guard let leaving else { return true }
        return button.map(leaving.contains) ?? false
    }
}
