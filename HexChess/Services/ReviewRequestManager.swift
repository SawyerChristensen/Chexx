//
//  ReviewRequestManager.swift
//  HexChess
//

import Foundation
import StoreKit
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Asks for an App Store review. The app asks whenever a player has done well: won a game against
/// the CPU or another person, or solved the daily puzzle two days running. It keeps no count of
/// its own and no days between asks: whether anything is shown is the system's choice, at most
/// three times a year.
/// `AppComposition` builds the one the app uses.
class ReviewRequestManager {
    init() {}

    /// Shown from a window scene on iOS, and a view controller on the Mac: whichever is in front
    /// once `delay` is over, so an app put away in the meantime asks nothing.
    func requestReview(after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            #if canImport(UIKit)
            let context = UIApplication.shared.connectedScenes
                .first { $0.activationState == .foregroundActive } as? UIWindowScene
            #elseif os(macOS)
            let context = NSApplication.shared.activeWindow?.contentViewController
            #endif
            guard let context else { return }
            AppStore.requestReview(in: context)
        }
    }
}
