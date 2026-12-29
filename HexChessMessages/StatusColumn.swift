import UIKit

extension UIView {
    /// How far down this view, from its top, the camera, the clock and the battery reach in the
    /// column an iPhone Duo keeps for them down one side. Under them the column is empty, though
    /// the safe area leaves it out all the way down, and a board kept to the safe area stood left
    /// of the window's middle. Nil where the system has no such column.
    var statusColumnDepth: CGFloat? {
        guard #available(iOS 27.1, *) else { return nil }
        let edge: NSDirectionalRectEdge
        switch traitCollection.verticalBarEdge {
        case .leading: edge = .leading
        case .trailing: edge = .trailing
        default: return nil
        }
        // Where the system would start a bar of its own down that side: as wide as its bars are.
        return directionalEdgeInsets(for: .bar(onEdge: edge, extent: 60)).top
    }
}
