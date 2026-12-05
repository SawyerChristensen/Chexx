#if canImport(UIKit)
import SwiftUI
import UIKit

extension View {
    /// Keeps `pill` up to date with the frame, in global coordinates, of the tab bar's buttons where
    /// they float along the bottom of a phone's screen with room for a button beside them on either
    /// side (`BesideTabBar`): an iPhone Duo held upright, open or partly open like a laptop. Nil
    /// where there is no such room: an iPhone's tab bar is nearly as wide as its screen, and an
    /// iPhone Duo's runs down the side when it is closed or open like a book. An iPad's, along the
    /// top, keeps the top bar's buttons beside it as they are.
    ///
    /// The tab bar is measured where it is laid out on screen. While it is hidden or away (a game
    /// hides it), the last measure stands, and a page with no tab bar does not ask
    /// (`HomeTopBar`'s `hasTabBar`).
    func readsTabBarSides(_ pill: Binding<CGRect?>) -> some View {
        background(TabBarSideReader(pill: pill).allowsHitTesting(false))
    }
}

/// A view that takes no part in the layout and measures the tab bar of the tab bar controller it is
/// in, whenever its own width changes (turning, folding) and whenever it comes on screen.
private struct TabBarSideReader: UIViewRepresentable {
    @Binding var pill: CGRect?

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.report = { pill = $0 }
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.report = { pill = $0 }
    }

    final class ReaderView: UIView {
        var report: (CGRect?) -> Void = { _ in }
        private var reported: CGRect??

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            // UIKit calls these on the main thread, as it does everything a view sees.
            registerForTraitChanges([UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self]) {
                (view: ReaderView, _: UITraitCollection) in
                view.measureLater()
            }
            if #available(iOS 27.1, *) {
                registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
                    (view: ReaderView, _: UITraitCollection) in
                    view.measureLater()
                }
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not used")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            measureLater()
            // Back from a game, the tab bar comes back a moment after the page does.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                self?.measureLater()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            measureLater()
        }

        /// After the update UIKit is in the middle of, which SwiftUI may be running, once the tab
        /// bar has been laid out for it too.
        private func measureLater() {
            Task { @MainActor [weak self] in
                guard let self, let measure = self.measure() else { return }
                guard self.reported != .some(measure) else { return }
                self.reported = .some(measure)
                self.report(measure)
            }
        }

        /// The tab bar's buttons where there is room beside them, `.some(nil)` where there is not,
        /// and nil where the tab bar cannot be measured now (hidden, away, or not yet laid out).
        private func measure() -> CGRect?? {
            guard let window else { return nil }
            if traitCollection.userInterfaceIdiom != .phone { return .some(nil) }
            if #available(iOS 27.1, *), traitCollection.verticalBarEdge != .unspecified {
                return .some(nil)
            }
            let controller = sequence(first: self as UIResponder, next: { $0.next })
                .lazy.compactMap { $0 as? UITabBarController }.first
            guard let bar = controller?.tabBar, bar.window === window, !bar.isHidden else { return nil }
            if #available(iOS 18, *), controller?.isTabBarHidden == true { return nil }
            bar.layoutIfNeeded()
            // The bar's own frame is as wide as the screen; its buttons float in a pill inside it.
            // Over a scrolling page the bar also holds an empty view at its corner, left out.
            let pill = bar.subviews
                .filter { !$0.isHidden && $0.alpha > 0 && !$0.frame.isEmpty }
                .reduce(CGRect.null) { $0.union($1.frame) }
            guard !pill.isNull, pill.height > 0 else { return nil }
            let frame = bar.convert(pill, to: window)
            guard frame.maxY <= window.bounds.maxY + 1 else { return nil } // sliding away
            let room = frame.height + TabBarSide.gap + TabBarSide.margin
            let fits = frame.midY > window.bounds.midY
                && frame.minX >= room && window.bounds.maxX - frame.maxX >= room
            return .some(fits ? frame : nil)
        }
    }
}
#endif
