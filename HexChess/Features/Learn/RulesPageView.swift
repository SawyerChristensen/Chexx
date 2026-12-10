import HexChessUI
import SwiftUI

/// A page of the rules, in a column or on its own.
///
/// In a column it is as tall as it needs, under a rule if another page comes before it, as the
/// rules always looked. On its own (`isPaged`) it fills the frame it is given, its number at its
/// foot like a book's, and never scrolls: a page is a page. A piece's diagram is drawn the same
/// size as the other pieces' (`bookPictureHeight`), any other as large as the text leaves room for;
/// where the text needs more, at the largest text sizes, the diagram gives up its room first, and
/// then the text is drawn smaller.
struct RulesPageView: View {
    let page: RulesPage
    let isPaged: Bool

    @Environment(\.bookPictureHeight) private var pictureHeight

    /// Between a page's headings, paragraphs and diagrams.
    static let spacing: CGFloat = 10
    /// Between a page and its number.
    static let numberSpacing: CGFloat = 8

    var body: some View {
        Group {
            if isPaged {
                paged
            } else {
                inColumn
            }
        }
        // A phone's sizes, on the Mac too, whose own are a quarter smaller (`Font.phone`): a book
        // read there was set too small (Sawyer, December 2026).
        .font(.phone(.body))
        .fontDesign(.serif)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Learn.page(page.number))
    }

    private var inColumn: some View {
        VStack(spacing: Self.spacing) {
            if page != .introduction {
                Divider()
                    .padding(10)
            }
            RulesPageContent(page: page)
        }
    }

    private var paged: some View {
        VStack(spacing: Self.numberSpacing) {
            VStack(spacing: Self.spacing) {
                RulesPageContent(page: page)
                    .environment(\.isBookPage, true)
                    .environment(\.bookPictureHeight, page.sharesPictureSize ? pictureHeight : nil)
            }
            // At the largest text sizes, smaller rather than cut off.
            .minimumScaleFactor(0.5)
            // A page without a picture would be text at the top and a blank below it.
            .frame(maxHeight: .infinity, alignment: page.hasPicture ? .top : .opticalMiddle)
            PageNumber(page: page)
        }
    }
}

/// A page of the rules on its own without its diagrams, only as tall as the rest needs at the width
/// it is given, its number included: measured, unseen, for the room it leaves its diagram
/// (`BookGeometry.pictureHeight(belowText:)`).
struct RulesPageText: View {
    let page: RulesPage

    var body: some View {
        VStack(spacing: RulesPageView.numberSpacing) {
            VStack(spacing: RulesPageView.spacing) {
                RulesPageContent(page: page)
            }
            PageNumber(page: page)
        }
        .font(.phone(.body))
        .fontDesign(.serif)
        .environment(\.isBookPage, true)
        .environment(\.omitsPictures, true)
    }
}

/// A page's number, at its foot like a book's.
private struct PageNumber: View {
    let page: RulesPage

    var body: some View {
        Text(page.number, format: .number)
            .font(.phone(.footnote))
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }
}

extension Alignment {
    /// Across, the middle; up and down, a little above it, where a book sets a short page: with as
    /// much space above as below, text looks low.
    fileprivate static let opticalMiddle = Alignment(horizontal: .center, vertical: VerticalAlignment(OpticalMiddle.self))
}

nonisolated private enum OpticalMiddle: AlignmentID {
    static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
        dimensions.height * 0.42
    }
}
