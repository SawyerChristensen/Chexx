import Foundation

/// A game's invite: its code as a link, `https://owlorchard.com/hexchess/join/ABCDEF`, which Share
/// Code sends beside the code in words (`HostMenu`), as Pocket Poker's private tables go out on
/// pocketpoker.app.
///
/// Where Hex Chess is installed, the system hands the link to the app: its Associated Domains
/// entitlement (`applinks:owlorchard.com`, in both entitlements files) and the site's association
/// file, which names this app for `/hexchess/join/*`. `HomeView` opens Join, which takes the code
/// and joins (`JoinMenu`). Anywhere else the link is a page on the studio's site with the code and
/// the App Store (the OwlOrchardWebsite repository, `build_hexchess_invite` in `tools/build.py`). A
/// link tapped before the app is installed is not remembered through the install: the friend taps it
/// again, or types the code. The link is a plain web address, so an Android app can open the same
/// ones. Under test, `-invite <link>` at launch stands in for the tap.
enum GameLink {
    /// Where invites go out: Hex Chess's part of the studio's site.
    static let home = URL(string: "https://owlorchard.com/hexchess/join")!

    /// The link to pass on for `code`'s game.
    static func url(for code: String) -> URL {
        home.appending(path: code)
    }

    /// The code `url` invites to, or nil if it is no invite.
    static func code(from url: URL) -> String? {
        let path = url.pathComponents
        guard url.scheme?.lowercased() == "https", url.host()?.lowercased() == home.host(),
              path.count == 4, path[1] == "hexchess", path[2] == "join"
        else { return nil }
        // A code and nothing else: no character taken out to make one.
        let code = CodeSlots.cleaned(path[3])
        return code.count == CodeSlots.length && code.count == path[3].count ? code : nil
    }
}
