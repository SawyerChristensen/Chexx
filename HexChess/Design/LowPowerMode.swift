import Foundation
import SwiftUI

extension View {
    /// Keeps `isOn` set to whether Low Power Mode is on, for as long as the view is shown. What
    /// only decorates, and moves for as long as it is on screen (the menu's breathing title, the
    /// light across SharePlay), holds still while it is on, as it does with Reduce Motion or Low
    /// Motion (Sawyer, December 2026): such a loop keeps the main thread drawing at the screen's
    /// rate. A view starts `isOn` at `ProcessInfo`'s value, so that it is right from the first frame.
    func readsLowPowerMode(_ isOn: Binding<Bool>) -> some View {
        task {
            isOn.wrappedValue = ProcessInfo.processInfo.isLowPowerModeEnabled
            let changes = NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange)
            for await _ in changes {
                isOn.wrappedValue = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}
