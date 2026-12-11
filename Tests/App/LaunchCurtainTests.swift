import CoreGraphics
import XCTest
@testable import HexChess

/// The launch animation's board and timing (`LaunchGrid`, `LaunchChoreography`): it starts as the
/// launch picture, the king glides to the tile nearest the menu's logo and lands on the logo, and
/// the tiles fade from that tile outwards.
@MainActor
final class LaunchCurtainTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)
    private lazy var grid = LaunchGrid(side: LaunchGrid.phoneSide, in: phone)

    // MARK: - The board

    func testTheKingsTileIsInTheMiddleOfTheWindowInTheMiddleShade() {
        XCTAssertEqual(grid.centre(of: .middle), CGPoint(x: 201, y: 437))
        XCTAssertEqual(grid.shade(of: .middle), 0)
    }

    func testNoTwoTilesThatTouchAreAlike() {
        let neighbours = [(1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1)]
        for tile in grid.tiles(in: phone) {
            for (dq, dr) in neighbours {
                let next = LaunchGrid.Tile(q: tile.q + dq, r: tile.r + dr)
                XCTAssertNotEqual(grid.shade(of: tile), grid.shade(of: next), "\(tile) and \(next)")
                // Neighbours' centres are a tile's height apart.
                XCTAssertEqual(
                    hypot(grid.centre(of: tile).x - grid.centre(of: next).x,
                          grid.centre(of: tile).y - grid.centre(of: next).y),
                    3.squareRoot() * LaunchGrid.phoneSide, accuracy: 0.001)
            }
        }
    }

    func testEveryPointIsOnTheTileWhoseCentreIsNearest() {
        for tile in grid.tiles(in: phone) {
            let centre = grid.centre(of: tile)
            XCTAssertEqual(grid.tile(at: centre), tile)
            // Most of the way to a corner is still on the tile.
            XCTAssertEqual(grid.tile(at: CGPoint(x: centre.x + 0.9 * grid.side, y: centre.y)), tile)
        }
    }

    func testTheTilesCoverTheWholeWindow() {
        let tiles = Set(grid.tiles(in: phone))
        for x in stride(from: 0, through: phone.width, by: 10) {
            for y in stride(from: 0, through: phone.height, by: 10) {
                XCTAssert(tiles.contains(grid.tile(at: CGPoint(x: x, y: y))), "(\(x), \(y)) is bare")
            }
        }
    }

    // MARK: - The king's way to the logo

    /// On a phone the logo is over the buttons, in the middle: the king goes straight up its column.
    func testOverTheButtonsTheKingGoesUp() {
        let logo = CGRect(x: 133, y: 150, width: 136, height: 136)
        let stop = choreography(logo: logo).stop
        XCTAssertEqual(stop.q, 0)
        XCTAssertLessThan(stop.r, 0)
    }

    /// A logo a little to one side, as a closed iPhone Duo's beside its tab rail, still sends the
    /// king straight up, not up a diagonal to the tile nearest the logo.
    func testALogoALittleToOneSideStillSendsTheKingStraightUp() {
        let duo = CGSize(width: 440, height: 640)
        let logo = CGRect(x: 120, y: 60, width: 124, height: 124)
        let dance = LaunchChoreography(
            grid: LaunchGrid(side: LaunchGrid.phoneSide, in: duo), size: duo, logo: logo, isStill: false)
        XCTAssertNotEqual(dance.grid.tile(at: CGPoint(x: logo.midX, y: logo.midY)).q, 0, "the nearest tile is off the column")
        XCTAssertEqual(dance.stop.q, 0)
        XCTAssertEqual(
            dance.grid.centre(of: dance.stop).y, logo.midY, accuracy: dance.grid.side * 3.squareRoot() / 2)
    }

    /// On a window wider than tall the logo is beside the buttons, at the left: the king goes left.
    func testBesideTheButtonsTheKingGoesLeft() {
        let wide = CGSize(width: 1376, height: 1032)
        let logo = CGRect(x: 250, y: 400, width: 200, height: 200)
        let stop = LaunchChoreography(
            grid: LaunchGrid(side: LaunchGrid.padSide, in: wide), size: wide, logo: logo, isStill: false
        ).stop
        XCTAssertLessThan(stop.q, 0)
        XCTAssertLessThan(abs(LaunchGrid(side: LaunchGrid.padSide, in: wide).centre(of: stop).y - 500), 60)
    }

    func testTheKingStartsAsTheLaunchPictureHasItAndEndsOnTheLogo() {
        let logo = CGRect(x: 133, y: 150, width: 136, height: 136)
        let dance = choreography(logo: logo)

        let first = dance.king(at: 0)
        XCTAssertEqual(first.frame, CGRect(centre: CGPoint(x: 201, y: 437), side: 63))
        XCTAssertEqual(first.opacity, 1)
        XCTAssertEqual(first.onPage, 0)

        // On the stop tile, at the launch picture's size, between the glide and the growing.
        let landed = dance.king(at: LaunchChoreography.glide)
        XCTAssertEqual(landed.frame.centre.x, grid.centre(of: dance.stop).x, accuracy: 0.001)
        XCTAssertEqual(landed.frame.centre.y, grid.centre(of: dance.stop).y, accuracy: 0.001)
        XCTAssertEqual(landed.frame.width, 63, accuracy: 0.001)

        let last = dance.king(at: dance.duration)
        XCTAssertEqual(last.frame.minX, logo.minX, accuracy: 0.001)
        XCTAssertEqual(last.frame.minY, logo.minY, accuracy: 0.001)
        XCTAssertEqual(last.frame.width, logo.width, accuracy: 0.001)
        XCTAssertEqual(last.opacity, 1)
        XCTAssertEqual(last.onPage, 1)
    }

    func testTheTilesFadeFromTheKingsStopOutwardsAndAreGoneAtTheEnd() {
        let dance = choreography(logo: CGRect(x: 133, y: 150, width: 136, height: 136))
        let far = grid.tile(at: CGPoint(x: phone.width, y: phone.height))
        let tiles = grid.tiles(in: phone)

        for tile in tiles {
            XCTAssertEqual(dance.opacity(of: tile, at: 0), 1, "\(tile) fades before the king lands")
        }
        let soonAfter = LaunchChoreography.glide + 0.1
        XCTAssertLessThan(dance.opacity(of: dance.stop, at: soonAfter), 1)
        XCTAssertEqual(dance.opacity(of: far, at: soonAfter), 1)
        for tile in tiles {
            XCTAssertEqual(dance.opacity(of: tile, at: dance.duration), 0, accuracy: 1e-9, "\(tile) is left")
        }
    }

    /// Ring by ring, not a soft wash across several (Sawyer, December 2026): a ring's tiles fade
    /// together, and at no moment are more than two rings part way.
    func testTheTilesFadeARingAtATime() {
        for (size, side, logo) in [
            (phone, LaunchGrid.phoneSide, CGRect(x: 133, y: 150, width: 136, height: 136)),
            (CGSize(width: 1376, height: 1032), LaunchGrid.padSide, CGRect(x: 180, y: 380, width: 218, height: 218)),
        ] {
            let grid = LaunchGrid(side: side, in: size)
            let dance = LaunchChoreography(grid: grid, size: size, logo: logo, isStill: false)
            let tiles = grid.tiles(in: size)
            XCTAssertLessThanOrEqual(dance.step, LaunchChoreography.longestStep)
            for time in stride(from: 0, through: dance.duration, by: 0.01) {
                var fading: [Int: Double] = [:]
                for tile in tiles {
                    let opacity = dance.opacity(of: tile, at: time)
                    guard opacity > 0, opacity < 1 else { continue }
                    let ring = grid.steps(from: dance.stop, to: tile)
                    if let other = fading[ring] {
                        XCTAssertEqual(opacity, other, accuracy: 0.0001, "ring \(ring) at \(time)")
                    }
                    fading[ring] = opacity
                }
                XCTAssertLessThanOrEqual(fading.count, 2, "rings \(fading.keys.sorted()) at \(time) in \(size)")
            }
        }
    }

    /// A launch into a game or another tab: no logo to fly to.
    func testWithNoLogoTheKingFadesWhereItStands() {
        let dance = choreography(logo: nil)
        XCTAssertEqual(dance.stop, .middle)
        XCTAssertEqual(dance.king(at: dance.duration).frame, dance.king(at: 0).frame)
        XCTAssertEqual(dance.king(at: dance.duration).opacity, 0)
        XCTAssertLessThan(dance.opacity(of: .middle, at: 0.1), 1)
        for tile in grid.tiles(in: phone) {
            XCTAssertEqual(dance.opacity(of: tile, at: dance.duration), 0, accuracy: 1e-9)
        }
    }

    /// Low Motion: the board fades as one, nothing moving.
    func testStillTheBoardFadesAsOne() {
        let dance = LaunchChoreography(
            grid: grid, size: phone, logo: CGRect(x: 133, y: 150, width: 136, height: 136), isStill: true)
        XCTAssertEqual(dance.duration, LaunchChoreography.stillFade)
        XCTAssertEqual(dance.king(at: 0.15).frame, dance.king(at: 0).frame)
        let halfway = dance.opacity(of: .middle, at: 0.15)
        for tile in grid.tiles(in: phone) {
            XCTAssertEqual(dance.opacity(of: tile, at: 0.15), halfway, accuracy: 0.001)
        }
        XCTAssertEqual(dance.king(at: dance.duration).opacity, 0)
    }

    // MARK: - The window under the board

    /// Where the animation does not play (the Mac, UI tests), the window is built at once.
    func testWithoutTheBoardTheWindowIsBuiltAtOnce() {
        XCTAssertTrue(LaunchHandoff(isCovering: false).showsWindow)
    }

    /// Under the board the first frame is the board alone, which has iOS make the app active
    /// sooner; the window is built once it is.
    func testUnderTheBoardTheWindowWaitsToBeBuilt() {
        let handoff = LaunchHandoff(isCovering: true)
        XCTAssertFalse(handoff.showsWindow)
        XCTAssertFalse(handoff.windowIsReady)
        handoff.showWindow()
        XCTAssertTrue(handoff.showsWindow)
        XCTAssertFalse(handoff.windowIsReady, "not until it has appeared")
    }

    /// The king sets off once he knows where the logo is, where the menu is shown; over a game or
    /// another tab there is nothing to wait for.
    func testTheKingWaitsForTheLogoOnlyWhereTheMenuIsShown() {
        let handoff = LaunchHandoff(isCovering: true)
        handoff.showWindow()
        handoff.windowHasAppeared = true
        XCTAssertTrue(handoff.windowIsReady, "no menu: the king fades where he stands")
        handoff.menuIsShown = true
        XCTAssertFalse(handoff.windowIsReady, "the logo is not placed yet")
        handoff.logoFrame = CGRect(x: 133, y: 150, width: 136, height: 136)
        XCTAssertTrue(handoff.windowIsReady)
    }

    private func choreography(logo: CGRect?) -> LaunchChoreography {
        LaunchChoreography(grid: grid, size: phone, logo: logo, isStill: false)
    }
}
