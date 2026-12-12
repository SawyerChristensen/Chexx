import SwiftUI

/// The Play tab's pages turn into one another rather than one fading out and the next fading in.
/// Every page keeps the main menu's shape, a big filled button over a pair (`MenuSlot`), and the
/// buttons that stand in the same place turn into one another, as Pocket Poker's bars do: the
/// button stays, and only its words change. Single Player becomes a page's New Game and Online its
/// Resume; on the Online page they are Random Match, Host and Join, and Host and Join turn them
/// over again (Get Game Code and iMessage Game; Enter Code and Bluetooth). Pass & Play becomes a page's
/// Back where it has one, on an iPhone Duo (`MenuBackButton`), and elsewhere fades. The logo
/// shrinks and grows on its own, being the same view on every page, and its title turns into the
/// next page's name on its own too (`MenuTitle`).
///
/// A button marks itself with `morphs(as:)`, naming the place it stands in; anything else on a
/// page is marked `fadesAsPageLeaves()`. Opening a page (`PlayTab`), the next page is put under
/// this one, its buttons on these buttons' shapes with their words out of sight (`menuArriving`).
/// Then, in one short animation, the old page leaves its shapes to the new page's (`menuLeaving`)
/// and both glide as one to the new places, the old words blurring out over the new words blurring
/// in. Whatever has no counterpart fades out first, or in last. At no moment are two of a button's shapes on
/// the screen, and its words never leave it blank. Both pages are on screen, and live, for the
/// whole turn: a view on its way out by a transition no longer hears its environment.
///
/// The words are whatever a button's face holds (`menuButtonFace(_:)`): a title, a game's code, a
/// spinner. A page changing a button in place, as Join's Enter Code turns into the code being
/// typed, brings the new words in the same way (`AnyTransition.menuWordsReplace`).

/// Where a button stands on a Play page, each named for the main menu's button there.
enum MenuSlot: Hashable {
    /// The big filled button on top: Single Player; New Game, Random Match, Get Game Code, Enter
    /// Code.
    case featured
    /// The left of the pair under it: Pass & Play; Host on the Online page, or a page's own Back.
    case leading
    /// The right of the pair: Online; Resume, Join, iMessage Game, Bluetooth.
    case trailing
}

extension View {
    /// Marks this as the button standing in `slot` (see `MenuSlot`), which turns into the button in
    /// the same place on the next page; `nil` marks nothing, and fades like the rest of the page.
    func morphs(as slot: MenuSlot?) -> some View {
        modifier(MenuMorph(slot: slot))
    }

    /// Fades out as the page leaves, ahead of the buttons that turn into the next page's, and in
    /// as the next page comes.
    func fadesAsPageLeaves() -> some View {
        modifier(MenuMorph(slot: nil))
    }
}

extension EnvironmentValues {
    /// Where the Play tab's buttons find their counterparts; `PlayTab` sets it. See `morphs(as:)`.
    @Entry var menuMorphs: Namespace.ID? = nil
    /// While a page is put under the one it replaces, before the turn: the places whose buttons
    /// have counterparts on that page. Nil otherwise.
    @Entry var menuArriving: Set<MenuSlot>? = nil
    /// While a page turns into the next: the places whose buttons have counterparts there. Nil
    /// otherwise.
    @Entry var menuLeaving: Set<MenuSlot>? = nil
    /// The words on the menu's buttons in here are out of sight, blurred away; their shapes stay
    /// (`menuButtonFace(_:)`).
    @Entry var menuWordsHidden = false
    /// The shapes of the menu's buttons in here are gone at once: the buttons taking their places
    /// draw their own beneath.
    @Entry var menuFacesHandedOver = false
}

extension Animation {
    /// What has no counterpart on the next page goes early in the turn (`fadesAsPageLeaves()`)...
    static let menuFadeOut = Animation.easeOut(duration: 0.1)
    /// ...and comes in late in it.
    static let menuFadeIn = Animation.easeOut(duration: 0.16).delay(0.08)
}

extension AnyTransition {
    /// One of a page's buttons changing in place: the new words blur in on a shape that is there
    /// at once, and the old button goes at once.
    static var menuWordsReplace: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: MenuWordsIn(isHidden: true), identity: MenuWordsIn(isHidden: false)),
            removal: .identity)
    }
}

private struct MenuWordsIn: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        content.transformEnvironment(\.menuWordsHidden) { $0 = $0 || isHidden }
    }
}

private struct MenuMorph: ViewModifier {
    let slot: MenuSlot?

    @Environment(\.menuMorphs) private var namespace
    @Environment(\.menuArriving) private var arriving
    @Environment(\.menuLeaving) private var leaving

    func body(content: Content) -> some View {
        Group {
            if let namespace, let slot {
                // The page at rest is where the buttons are; one under it, or on its way out,
                // follows.
                content.matchedGeometryEffect(id: slot, in: namespace, isSource: changing == nil)
            } else {
                content
            }
        }
        .transformEnvironment(\.menuWordsHidden) { $0 = $0 || turnsOver }
        .transformEnvironment(\.menuFacesHandedOver) { $0 = $0 || (turnsOver && leaving != nil) }
        // Gone early in the turn and back late in it, so that it never lingers across the buttons
        // gliding past: the turn's own curve would leave it half there for most of it.
        .animation(isShown ? .menuFadeIn : .menuFadeOut) { $0.opacity(isShown ? 1 : 0) }
    }

    /// The places with counterparts, while this page comes or goes.
    private var changing: Set<MenuSlot>? { leaving ?? arriving }

    /// The page is turning, and this button has a counterpart on the other page: its words are
    /// still to come, or go, and its shape is there, or is handed over.
    private var turnsOver: Bool {
        guard let slot, let changing else { return false }
        return changing.contains(slot)
    }

    /// Out of sight while the page turns, unless it is a button with a counterpart.
    private var isShown: Bool {
        guard let changing else { return true }
        return slot.map(changing.contains) ?? false
    }
}
