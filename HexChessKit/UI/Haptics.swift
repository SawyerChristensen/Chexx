#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// A tap or a buzz. On a Mac, which has no haptic engine for these, a trackpad click instead.
@MainActor
public enum HapticManager {
    public enum ImpactStyle: Sendable {
        case light, medium, heavy, soft, rigid
    }

    public enum NotificationType: Sendable {
        case success, warning, error
    }

    /// A piece put down.
    public static func playImpact(style: ImpactStyle) {
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: style.uiKitStyle)
        generator.prepare()
        generator.impactOccurred()
        #elseif os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        #endif
    }

    /// Check, a win, or a move the rules refuse.
    public static func playNotification(type: NotificationType) {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type.uiKitType)
        #elseif os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        #endif
    }
}

#if canImport(UIKit)
private extension HapticManager.ImpactStyle {
    var uiKitStyle: UIImpactFeedbackGenerator.FeedbackStyle {
        switch self {
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        case .soft: .soft
        case .rigid: .rigid
        }
    }
}

private extension HapticManager.NotificationType {
    var uiKitType: UINotificationFeedbackGenerator.FeedbackType {
        switch self {
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }
}
#endif
