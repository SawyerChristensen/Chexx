#if os(iOS)
import SwiftUI

/// The rules turned a screen at a time as Apple's Books turns a book by default (Slide, since
/// iOS 16): the page under the reader's finger slides off towards the leading side, a shadow along
/// its edge, and the next lies still beneath it; going back, the page before slides in over it. A tap
/// in the outer third of either side turns too, as does VoiceOver's three-finger swipe, and the
/// table of contents turns straight to a page. (The arrow keys are `TurnButtons`'.)
///
/// A screen is one page, or two facing pages (`BookGeometry`); on an iPhone Duo open like a book,
/// one each side of the fold. Not in use: the pages curl over (`CurlReader`, `LearnBook.pageTurn`).
struct SlideReader: View {
    let geometry: BookGeometry
    /// The first page on screen: where the reader is.
    @Binding var bookmark: Int
    /// A page the table of contents asks for; the reader turns to it and clears it.
    @Binding var request: RulesPage?

    /// How far the reader has turned from the screen at the bookmark: on towards the next screen
    /// if positive, back towards the one before if negative, a whole screen at 1 or -1.
    @State private var pull: CGFloat = 0
    /// A turn is finishing by itself; another waits until it has.
    @State private var isTurning = false
    /// Whether the drag under way turns pages, decided as it starts: an upright one scrolls a page
    /// whose text does not fit (`RulesPageView`).
    @State private var dragTurns: Bool?
    /// How many times each page has left the screen (`pageVisit`).
    @State private var visits: [Int: Int] = [:]
    @Environment(\.layoutDirection) private var layoutDirection

    private var screen: Int { geometry.screen(of: bookmark) }
    private var width: CGFloat { max(geometry.size.width, 1) }
    /// Which way the leading side is on screen: left, or right in Arabic and Hebrew. A drag's
    /// translation and a tap's location are measured from the left whatever the language (an
    /// offset is not: see `sheet(_:)`).
    private var leading: CGFloat { layoutDirection == .rightToLeft ? 1 : -1 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The screen before on top, then the one being read, the next at the bottom.
            ForEach(neighbours, id: \.self) { index in
                sheet(index)
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        .clipped()
        .contentShape(Rectangle())
        // Turning an iPad or folding an iPhone Duo, the pages glide to their new places.
        .animation(.smooth, value: geometry.arrangement)
        .gesture(drag)
        .onTapGesture(coordinateSpace: .local) { location in
            turnTowards(location)
        }
        .onChange(of: request) {
            guard let request else { return }
            self.request = nil
            turn(to: request.rawValue)
        }
        .accessibilityScrollAction { edge in
            turn(by: edge == .trailing ? 1 : edge == .leading ? -1 : 0)
        }
    }

    /// The screens a turn can uncover, about the one being read, the one before last so that it
    /// lies on top.
    private var neighbours: [Int] {
        let last = geometry.screens(for: RulesPage.allCases.count) - 1
        return (screen - 1...screen + 1).reversed().filter { (0...last).contains($0) }
    }

    /// Screen `index`, as far towards the leading side as the turn has slid it: the one before off
    /// the screen until the reader turns back, the next still beneath the one being read.
    private func sheet(_ index: Int) -> some View {
        let distance: CGFloat = switch index - screen {
        case -1: 1 + min(pull, 0)
        case 0: max(pull, 0)
        default: 0
        }
        return ScreenOfPages(geometry: geometry, screen: index, visits: visits)
            .shadow(color: .black.opacity(distance > 0 && distance < 1 ? 0.18 : 0), radius: 12)
            // An offset is measured in the reading direction, from the right in Arabic and Hebrew:
            // a negative one is towards the leading side in every language.
            .offset(x: -distance * width)
            .accessibilityHidden(index != screen)
            .allowsHitTesting(index == screen)
    }

    // MARK: - Turning

    private var drag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isTurning else { return }
                if dragTurns == nil {
                    dragTurns = abs(value.translation.width) > abs(value.translation.height)
                }
                guard dragTurns == true else { return }
                let towards = value.translation.width * leading / width
                // Nothing before the first page or after the last.
                pull = canTurn(towards > 0 ? 1 : -1) ? min(max(towards, -1), 1) : 0
            }
            .onEnded { value in
                defer { dragTurns = nil }
                guard dragTurns == true, !isTurning, pull != 0 else { return }
                let towards = pull > 0 ? 1 : -1
                let flung = value.predictedEndTranslation.width * leading / width * CGFloat(towards)
                if abs(pull) > 0.5 || flung > 0.5,
                   let page = geometry.firstPage(turning: towards, from: bookmark) {
                    finish(towards, at: page)
                } else {
                    withAnimation(.smooth(duration: 0.25)) { pull = 0 }
                }
            }
    }

    private func canTurn(_ towards: Int) -> Bool {
        geometry.firstPage(turning: towards, from: bookmark) != nil
    }

    /// A tap in the outer third of either side turns back or on, as in Books; the middle is left
    /// to read.
    private func turnTowards(_ location: CGPoint) {
        let fromLeft = location.x / width
        let across = layoutDirection == .rightToLeft ? 1 - fromLeft : fromLeft
        turn(by: across < 1 / 3 ? -1 : across > 2 / 3 ? 1 : 0)
    }

    /// Turns `screens` screens on, or back if negative; ignored at either end of the book.
    private func turn(by screens: Int) {
        guard !isTurning, let page = geometry.firstPage(turning: screens, from: bookmark) else { return }
        finish(screens, at: page)
    }

    /// Turns to page `index`: the next screen or the one before slides, as if turned by hand; one
    /// further away fades in, as Books goes to a chapter.
    private func turn(to index: Int) {
        let screens = geometry.screen(of: index) - screen
        if screens == 0 || isTurning {
            bookmark = index
        } else if abs(screens) == 1 {
            finish(screens, at: index)
        } else {
            withAnimation(.smooth) { bookmark = index }
        }
    }

    /// Slides the rest of the way to the next screen or the one before, and keeps the place there:
    /// the screens then lie as they did, about the new one.
    private func finish(_ towards: Int, at page: Int) {
        isTurning = true
        withAnimation(.smooth(duration: 0.3)) {
            pull = CGFloat(towards)
        } completion: {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                // The pages turned away start again, now out of sight: turned back to, their pieces
                // are where they started. A screen further away is made again when it next comes.
                let left = geometry.firstPage(on: screen)
                for turned in left..<left + geometry.arrangement.pagesPerScreen {
                    visits[turned, default: 0] += 1
                }
                bookmark = page
                pull = 0
            }
            isTurning = false
        }
    }
}

/// One screen of the book: a page, or two facing pages, in their places (`BookGeometry.slots`), on
/// the menu's paper, which hides the screen beneath it.
private struct ScreenOfPages: View {
    let geometry: BookGeometry
    let screen: Int
    /// How many times each page has left the screen (`pageVisit`).
    let visits: [Int: Int]

    var body: some View {
        ZStack(alignment: .topLeading) {
            MenuBackground()
            ForEach(Array(geometry.slots.enumerated()), id: \.offset) { position, slot in
                if let page = RulesPage(rawValue: geometry.firstPage(on: screen) + position) {
                    RulesPageView(page: page, isPaged: true)
                        .environment(\.pageVisit, visits[page.rawValue, default: 0])
                        .frame(width: slot.width, height: slot.height)
                        .padding(.leading, slot.minX)
                        .padding(.top, slot.minY)
                }
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
    }
}
#endif
