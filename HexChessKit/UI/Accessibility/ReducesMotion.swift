import SwiftUI

/// Whether things should move less: the app's own Low Motion or the system's Reduce Motion, either
/// of them. A view that asked only for the first went on sliding and bouncing for a player who had
/// asked their whole phone not to.
///
///     @ReducesMotion private var reducesMotion: Bool
@propertyWrapper
@MainActor
public struct ReducesMotion: DynamicProperty {
    @AppStorage(.lowMotionEnabled) private var lowMotion: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var wrappedValue: Bool { lowMotion || reduceMotion }
}
