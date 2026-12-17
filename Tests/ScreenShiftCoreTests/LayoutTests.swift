#if SCREENSHIFT_STANDALONE_TESTS
import Foundation
#else
import XCTest
@testable import ScreenShiftCore
#endif

final class LayoutTests: XCTestCase {
    let external = DisplaySnapshot(uuid: "external", isBuiltin: false, x: 0, y: 0, width: 2560, height: 1440)
    let builtin = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: -1512, y: 229, width: 1512, height: 982)
    var pair: [DisplaySnapshot] { [builtin, external] }

    func testDefaultsUseLogicalDimensionsAndSharedEdgeCentering() throws {
        let left = try LayoutEngine.defaultLayout(for: .left, displays: pair.reversed())
        XCTAssertEqual(left.displays.first { $0.uuid == "builtin" }, DisplayPlacement(uuid: "builtin", x: -1512, y: 229, width: 1512, height: 982))
        let below = try LayoutEngine.defaultLayout(for: .below, displays: pair)
        XCTAssertEqual(below.displays.first { $0.uuid == "builtin" }, DisplayPlacement(uuid: "builtin", x: 524, y: 1440, width: 1512, height: 982))
    }

    func testOddAndLargerBuiltInDimensionsHaveSafeIntegerOrigins() throws {
        let small = DisplaySnapshot(uuid: "external", isBuiltin: false, x: 0, y: 0, width: 1000, height: 700)
        let big = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: 0, y: 700, width: 1501, height: 901)
        let below = try LayoutEngine.defaultLayout(for: .below, displays: [small, big])
        XCTAssertEqual(below.displays.first { $0.uuid == "builtin" }?.x, -250)
        let left = try LayoutEngine.defaultLayout(for: .left, displays: [small, big])
        XCTAssertEqual(left.displays.first { $0.uuid == "builtin" }?.y, -100)
    }

    func testUnsupportedSetsAreRejected() {
        for displays in [[], [builtin], pair + [external], [external, external],
                         [builtin, DisplaySnapshot(uuid: "external", isBuiltin: false, x: 0, y: 0, width: 0, height: 900)],
                         [builtin, DisplaySnapshot(uuid: "builtin", isBuiltin: false, x: 0, y: 0, width: 900, height: 900)]] {
            XCTAssertThrowsError(try LayoutEngine.validateDisplays(displays))
            XCTAssertNil(LayoutEngine.inferredPosition(displays))
        }
    }

    func testCapturePreservesCustomOffsetAndBuiltInAsPrimary() throws {
        let a = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: 0, y: 0, width: 1512, height: 982)
        let b = DisplaySnapshot(uuid: "external", isBuiltin: false, x: 1512, y: -300, width: 2560, height: 1440)
        let saved = try LayoutEngine.capture(as: .left, displays: [a, b])
        XCTAssertEqual(saved.displays[1].y, -300)
        XCTAssertEqual(saved.displays[0].x, 0)
        XCTAssertEqual(LayoutEngine.inferredPosition([a, b]), .left)
        XCTAssertThrowsError(try LayoutEngine.capture(as: .below, displays: [a, b]))
    }

    func testDisconnectedOverlappingCornerTouchAndOppositeSidesAreUnknown() {
        let cases: [(Int32, Int32)] = [(-1513, 0), (-1500, 0), (-1512, 1440), (2560, 0), (0, -982)]
        for (x, y) in cases {
            let a = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: x, y: y, width: 1512, height: 982)
            XCTAssertNil(LayoutEngine.inferredPosition([a, external]))
            XCTAssertThrowsError(try LayoutEngine.capture(as: .left, displays: [a, external]))
        }
    }

    func testSavedLayoutRequiresSameIdentitiesAndDimensionsButNotEnumerationOrder() throws {
        let saved = try LayoutEngine.capture(as: .left, displays: pair)
        XCTAssertNoThrow(try LayoutEngine.validate(saved, against: pair.reversed()))
        let resized = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: -1280, y: 0, width: 1280, height: 800)
        XCTAssertThrowsError(try LayoutEngine.validate(saved, against: [resized, external]))
        let stranger = DisplaySnapshot(uuid: "other", isBuiltin: false, x: 0, y: 0, width: 2560, height: 1440)
        XCTAssertThrowsError(try LayoutEngine.validate(saved, against: [builtin, stranger]))
    }

    func testSavedGeometryCannotHideDuplicateIdentitiesOrNoPrimary() throws {
        let valid = try LayoutEngine.capture(as: .left, displays: pair)
        XCTAssertThrowsError(try LayoutEngine.validate(SavedLayout(position: .left, displays: [valid.displays[0], valid.displays[0]]), against: pair))
        let shifted = valid.displays.map { DisplayPlacement(uuid: $0.uuid, x: $0.x + 10, y: $0.y + 10, width: $0.width, height: $0.height) }
        XCTAssertThrowsError(try LayoutEngine.validate(SavedLayout(position: .left, displays: shifted), against: pair))
    }

    func testExtremeCoordinatesDoNotOverflow() {
        let a = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: Int32.max, y: Int32.min, width: Int32.max, height: Int32.max)
        XCTAssertNil(LayoutEngine.inferredPosition([a, external]))
        XCTAssertThrowsError(try LayoutEngine.capture(as: .below, displays: [a, external]))
    }

    func testUndoCanRestoreRightOrAboveWhileCaptureRequiresCorrectLabel() throws {
        for (x, y): (Int32, Int32) in [(2560, 0), (0, -982)] {
            let layout = SavedLayout(position: .left, displays: [
                DisplayPlacement(uuid: "builtin", x: x, y: y, width: 1512, height: 982),
                DisplayPlacement(uuid: "external", x: 0, y: 0, width: 2560, height: 1440)
            ])
            XCTAssertNoThrow(try LayoutEngine.validate(layout, against: pair))
        }
        let below = DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: 524, y: 1440, width: 1512, height: 982)
        XCTAssertEqual(LayoutEngine.inferredPosition([below, external]), .below)
        XCTAssertNoThrow(try LayoutEngine.capture(as: .below, displays: [below, external]))
    }
}
