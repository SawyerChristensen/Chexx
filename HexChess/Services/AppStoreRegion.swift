import Foundation
import StoreKit

/// The country of the App Store this device buys from, which decides the flags it hides
/// (`HiddenFlags`). StoreKit says so only asynchronously, so it is read at each launch and kept for
/// the next: from the second launch on, it is known from the first frame.
///
/// A launch with `-storefront CHN` stands in for StoreKit's answer (`UserDefaults` reads a launch
/// argument before what is kept), for trying the app as a player in China would see it.
enum AppStoreRegion {
    /// Three letters, "CHN"; nil until StoreKit has answered once.
    static func remembered(in defaults: UserDefaults = .standard) -> String? {
        defaults.string(for: .storefront)
    }

    /// Asks StoreKit, and keeps its answer. Not under test: offline nothing is asked of anyone.
    static func update(in defaults: UserDefaults = .standard) async {
        guard let storefront = await Storefront.current else { return }
        defaults.set(storefront.countryCode, for: .storefront)
    }
}
