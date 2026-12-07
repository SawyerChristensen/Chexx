import Foundation
import SwiftUI

/// The settings the app and its iMessage app both show, and both change: one choice, kept where
/// both can read it, so that a theme chosen in either is the other's too.
///
/// They are kept in the App Group's defaults (`UserDefaults.appGroup`): an extension cannot read
/// the app's own. The names are 1.x's where 1.x had the setting, and 1.x kept them in the app's
/// own defaults, so the app brings them over once (`bringOver`). Every other key the app owns is a
/// `SettingsKey`, in the app.
public enum SharedSetting: String, CaseIterable, Sendable {
    /// What the board and what goes with it are drawn in, an `AppTheme` id. Beige until another is
    /// chosen (`themed()`).
    case theme
    /// Dots on the tiles a picked-up piece may go to. 1.x's name.
    case highlightEnabled
    /// The files' letters and the ranks' numbers round the board's edge.
    case coordinatesEnabled
    case lowMotionEnabled
    case soundEffectsEnabled

    /// Spelled out for `UserDefaults`, which takes a `String`.
    public var name: String { rawValue }

    /// What a switch shows until it is first changed. The theme is no switch.
    public var isOnByDefault: Bool {
        switch self {
        case .highlightEnabled, .coordinatesEnabled, .soundEffectsEnabled: true
        case .lowMotionEnabled, .theme: false
        }
    }

    /// The App Group the app and its iMessage app are both in, as their entitlements name it.
    public static let appGroup = "group.SawyerChristensen.Chexx"

    /// Copies what the app kept in its own defaults, in 1.x and 2.0's first builds, to the shared
    /// ones. A setting already there is left alone: it was chosen since, in the iMessage app.
    public static func bringOver(from old: UserDefaults, to shared: UserDefaults) {
        guard old !== shared else { return }
        for setting in allCases where shared.object(forKey: setting.name) == nil {
            guard let value = old.object(forKey: setting.name) else { continue }
            shared.set(value, forKey: setting.name)
        }
    }
}

extension UserDefaults {
    /// Where the shared settings are kept: the App Group's defaults, which the app and its
    /// iMessage app both read and write. A change made in one reaches the other while it runs.
    ///
    /// On a Mac, the app's own: it has no iMessage app and is in no App Group.
    @MainActor public static let appGroup: UserDefaults = {
        #if os(macOS)
        .standard
        #else
        UserDefaults(suiteName: SharedSetting.appGroup) ?? .standard
        #endif
    }()

    /// A shared switch: `isOnByDefault` until it is first changed.
    public func isOn(_ setting: SharedSetting) -> Bool {
        object(forKey: setting.name) as? Bool ?? setting.isOnByDefault
    }
}

extension AppStorage where Value == Bool {
    /// A shared switch, in the shared defaults: `@AppStorage(.highlightEnabled) var highlight`.
    @MainActor public init(_ setting: SharedSetting, store: UserDefaults = .appGroup) {
        self.init(wrappedValue: setting.isOnByDefault, setting.name, store: store)
    }
}

extension AppStorage where Value == AppTheme {
    /// The theme chosen, in the shared defaults. An id this version does not know reads as beige.
    @MainActor public init(_ setting: SharedSetting, store: UserDefaults = .appGroup) {
        self.init(wrappedValue: .beige, setting.name, store: store)
    }
}
