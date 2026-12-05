#if canImport(UIKit)
import SwiftUI
import UIKit

extension View {
    /// Keeps `hasVerticalBar` up to date with whether the system's bars run down the side of the
    /// screen here, as on an iPhone Duo closed or open like a book, rather than along the top and
    /// bottom. UIKit tells its views (`verticalBarEdge`, iOS 27.1); SwiftUI does not pass it on.
    func readsVerticalBar(_ hasVerticalBar: Binding<Bool>) -> some View {
        background(VerticalBarReader(hasVerticalBar: hasVerticalBar).allowsHitTesting(false))
    }
}

/// A view that takes no part in the layout and reports its trait collection's vertical bar edge.
private struct VerticalBarReader: UIViewRepresentable {
    @Binding var hasVerticalBar: Bool

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.report = { hasVerticalBar = $0 }
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.report = { hasVerticalBar = $0 }
    }

    final class ReaderView: UIView {
        var report: (Bool) -> Void = { _ in }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            if #available(iOS 27.1, *) {
                // UIKit calls this on the main thread, as it does everything a view sees.
                registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
                    (view: ReaderView, _: UITraitCollection) in
                    view.reportLater()
                }
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not used")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            reportLater()
        }

        /// After the update UIKit is in the middle of, which SwiftUI may be running.
        private func reportLater() {
            guard #available(iOS 27.1, *) else { return }
            let hasVerticalBar = traitCollection.verticalBarEdge != .unspecified
            Task { @MainActor in report(hasVerticalBar) }
        }
    }
}
#endif
