import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension View {
    /// Keeps `isVisible` true while the on-screen keyboard is up, for screens that hide a button
    /// behind it. Never true on the Mac, which has no on-screen keyboard.
    ///
    /// `onReceive` ends with the view, unlike an observer added with
    /// `NotificationCenter.addObserver(forName:object:queue:using:)`, which the profile once added on
    /// every appearance and never removed.
    func tracksKeyboard(_ isVisible: Binding<Bool>) -> some View {
        #if canImport(UIKit)
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isVisible.wrappedValue = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isVisible.wrappedValue = false
        }
        #else
        self
        #endif
    }
}
