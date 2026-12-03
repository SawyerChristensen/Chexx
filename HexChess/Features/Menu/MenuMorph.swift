import SwiftUI

/// The Play tab's buttons turn into one another as a page opens or closes, rather than one fading
/// out and another fading in: each of the main menu's three buttons becomes the filled button of
/// the page it opens (Single Player and Pass & Play become New Game, Online becomes Random Match
/// or Resume), and turns back on the way out. The logo shrinks and grows on its own, being the
/// same view on every page.
///
/// A button marks itself with `morphs(as:)`, naming its page: on the main menu the page the button
/// opens, on a submenu the page itself. One button per page is marked at a time, so each pair is
/// one button going and one coming, and SwiftUI moves the one into the other's place.
///
/// Before the page changes, everything on it but the button that stays fades out (`PlayTab`
/// sets `menuLeaving` for that moment), so the button moves across a clear page rather than
/// through the old buttons fading out and the new ones fading in. Anything else on a page fades
/// with `fadesAsPageLeaves()`.
extension View {
    /// Marks this as the button that stands for `page` (see the extension's comment); `nil` marks
    /// nothing, and fades like the rest of the page.
    func morphs(as page: PlayTab.Page?) -> some View {
        modifier(MenuMorph(page: page))
    }

    /// Fades out as the page leaves, ahead of the button that turns into the next page's.
    func fadesAsPageLeaves() -> some View {
        modifier(MenuMorph(page: nil))
    }
}

extension EnvironmentValues {
    /// Where the Play tab's buttons find their counterparts; `PlayTab` sets it. See `morphs(as:)`.
    @Entry var menuMorphs: Namespace.ID? = nil
    /// While a page fades out ahead of the next: the page whose button stays. Nil otherwise.
    @Entry var menuLeaving: PlayTab.Page? = nil
}

private struct MenuMorph: ViewModifier {
    let page: PlayTab.Page?

    @Environment(\.menuMorphs) private var namespace
    @Environment(\.menuLeaving) private var leaving

    func body(content: Content) -> some View {
        Group {
            if let namespace, let page {
                content.matchedGeometryEffect(id: page, in: namespace)
            } else {
                content
            }
        }
        .opacity(leaving == nil || leaving == page ? 1 : 0)
    }
}
