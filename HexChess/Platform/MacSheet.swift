//
//  MacSheet.swift
//  HexChess
//

#if os(macOS)
import AppKit
import SwiftUI

extension EnvironmentValues {
    /// A sheet covers the window this is in: nothing here answers the pointer
    /// (`crossPlatformHoverEffect()`). AppKit keeps a click from what is under a sheet, but not
    /// the pointer, so a menu button under the leaderboard swept and darkened as it passed.
    @Entry var isUnderSheet = false
}

extension View {
    /// A sheet as a phone's full-screen cover behaves: nothing under it answers the pointer, and a
    /// click in the window around it closes it, as its close button does (Sawyer, December 2026:
    /// AppKit's sheet let the menu's buttons sweep under the leaderboard, and ignored a click
    /// outside it). A drag of the window by its title bar leaves it open.
    func macSheet<Content: View>(
        isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        self
            .environment(\.isUnderSheet, isPresented.wrappedValue)
            .sheet(isPresented: isPresented) {
                content()
                    .environment(\.isUnderSheet, false)
                    .background(ClickAroundCloses { isPresented.wrappedValue = false })
            }
    }
}

/// Watches, from inside a sheet, for a click in the window the sheet is on, and closes it then.
private struct ClickAroundCloses: NSViewRepresentable {
    let close: () -> Void

    func makeNSView(context: Context) -> Watcher { Watcher() }

    func updateNSView(_ view: Watcher, context: Context) { view.close = close }

    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stopWatching() }

    final class Watcher: NSView {
        var close: () -> Void = {}
        private var monitor: Any?
        /// Where the window under the sheet stood when the button went down in it: one that has
        /// moved by the time the button comes up was dragged, not clicked.
        private var pressedFrame: NSRect?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopWatching()
            guard window != nil else { return }
            // A local monitor is called on the main thread, from the app's own event loop. The
            // click goes on to AppKit, which keeps it from the window's content as before, and
            // still lets the title bar drag the window.
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                self?.watch(event)
                return event
            }
        }

        func stopWatching() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            pressedFrame = nil
        }

        private func watch(_ event: NSEvent) {
            guard let parent = window?.sheetParent, event.window === parent else {
                pressedFrame = nil
                return
            }
            if event.type == .leftMouseDown {
                pressedFrame = parent.frame
            } else if let pressedFrame {
                self.pressedFrame = nil
                if pressedFrame == parent.frame { close() }
            }
        }
    }
}
#endif
