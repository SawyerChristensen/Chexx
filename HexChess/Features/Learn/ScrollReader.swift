import SwiftUI

/// The rules in one column that scrolls, as Apple's Books shows a book in Scroll (in its Themes &
/// Settings): where the space stands upright with room for one page (`BookGeometry.scrolls`), a
/// phone, an iPhone Duo closed, an iPad held upright or a narrow Mac window. Each page follows the
/// one before under a rule, as the rules always looked.
///
/// The reader keeps its place (`bookmark`, the page at the top) when the space turns on its side
/// and the pages are turned instead, and comes back to it; the table of contents jumps straight
/// to a page, at once. A page scrolled wholly out of sight starts again, as a page turned does
/// (`pageVisit`): scrolled back to, its pieces are where they started.
struct ScrollReader: View {
    /// The widest the column is drawn, a readable line.
    let readableWidth: CGFloat
    /// The first page on screen: where the reader is.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader jumps to it and clears it.
    @Binding var request: RulesPage?

    /// The page at the top of the column.
    @State private var top: Int?
    /// How many times each page has left the screen (`pageVisit`).
    @State private var visits: [Int: Int] = [:]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(RulesPage.allCases) { page in
                    RulesPageView(page: page, isPaged: false)
                        .environment(\.pageVisit, visits[page.rawValue, default: 0])
                        .modifier(OutOfSight { visits[page.rawValue, default: 0] += 1 })
                        .id(page.rawValue)
                }
            }
            .scrollTargetLayout()
            .frame(maxWidth: readableWidth)
            .padding(BookGeometry.columnMargin)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition(id: $top, anchor: .top)
        .scrollBounceBehavior(.basedOnSize)
        .softTopEdge()
        .onAppear {
            // From the pages turned on a screen on its side, the page that was up.
            if bookmark > 0 { top = bookmark }
        }
        .onChange(of: top) {
            if let top { bookmark = top }
        }
        .onChange(of: request) {
            guard let request else { return }
            self.request = nil
            // At once, not scrolled to: a column rushing past at speed was too much to watch
            // (Sawyer, December 2026).
            top = request.rawValue
        }
    }
}

/// Says when the view has scrolled wholly out of sight. Before iOS 18 and macOS 15, never.
private struct OutOfSight: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, macOS 15, *) {
            // Seen while any of it is: under a hundredth, it has gone.
            content.onScrollVisibilityChange(threshold: 0.01) { isSeen in
                if !isSeen { action() }
            }
        } else {
            content
        }
    }
}
