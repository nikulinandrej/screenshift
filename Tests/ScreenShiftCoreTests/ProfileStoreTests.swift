#if SCREENSHIFT_STANDALONE_TESTS
import Foundation
#else
import XCTest
@testable import ScreenShiftCore
#endif

final class ProfileStoreTests: XCTestCase {
    var defaults: UserDefaults!
    var suite: String!
    let pair = [
        DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: -1512, y: 229, width: 1512, height: 982),
        DisplaySnapshot(uuid: "external", isBuiltin: false, x: 0, y: 0, width: 2560, height: 1440)
    ]
    override func setUp() {
        suite = "ScreenShift.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testProfilesSurviveNewStoreAndEnumerationOrder() throws {
        let store = ProfileStore(defaults: defaults)
        XCTAssertNil(try store.layout(for: .left, displays: pair))
        let left = try LayoutEngine.capture(as: .left, displays: pair)
        try store.save(left)
        let reopened = ProfileStore(defaults: defaults)
        XCTAssertEqual(try reopened.layout(for: .left, displays: pair.reversed()), left)
        XCTAssertEqual(try reopened.savedPositions(displays: pair), [.left])
        XCTAssertNil(try reopened.layout(for: .below, displays: pair))
    }

    func testResetOnlyRemovesCurrentDisplayPair() throws {
        let store = ProfileStore(defaults: defaults)
        let otherPair = [pair[0], DisplaySnapshot(uuid: "second-external", isBuiltin: false, x: 0, y: 0, width: 2560, height: 1440)]
        try store.save(LayoutEngine.capture(as: .left, displays: pair))
        let other = try LayoutEngine.capture(as: .left, displays: otherPair)
        try store.save(other)
        try store.reset(displays: pair)
        XCTAssertNil(try store.layout(for: .left, displays: pair))
        XCTAssertEqual(try store.layout(for: .left, displays: otherPair), other)
    }

    func testResolutionChangeRejectsStaleProfileAndResetRecovers() throws {
        let store = ProfileStore(defaults: defaults)
        try store.save(LayoutEngine.capture(as: .left, displays: pair))
        let resized = [DisplaySnapshot(uuid: "builtin", isBuiltin: true, x: -1280, y: 0, width: 1280, height: 800), pair[1]]
        XCTAssertThrowsError(try store.layout(for: .left, displays: resized))
        XCTAssertEqual(try store.savedPositions(displays: resized), [.left])
        try store.reset(displays: resized)
        XCTAssertNil(try store.layout(for: .left, displays: resized))
    }

    func testCorruptStorageFailsWithoutSilentlyDiscardingIt() throws {
        let bad = Data("not JSON".utf8)
        defaults.set(bad, forKey: ProfileStore.storageKey)
        let store = ProfileStore(defaults: defaults)
        XCTAssertThrowsError(try store.layout(for: .left, displays: pair))
        XCTAssertThrowsError(try store.save(LayoutEngine.capture(as: .left, displays: pair)))
        XCTAssertThrowsError(try store.reset(displays: pair))
        XCTAssertEqual(defaults.data(forKey: ProfileStore.storageKey), bad)
        store.resetAllProfiles()
        XCTAssertNil(try store.layout(for: .left, displays: pair))
    }

    func testSavingAnInvalidGeometryFailsBeforeWriting() throws {
        let invalid = SavedLayout(position: .left, displays: [DisplayPlacement(uuid: "one", x: 0, y: 0, width: 10, height: 10)])
        XCTAssertThrowsError(try ProfileStore(defaults: defaults).save(invalid))
        XCTAssertNil(defaults.object(forKey: ProfileStore.storageKey))
    }

    func testMislabeledPersistedGeometryCannotBeApplied() throws {
        let below = try LayoutEngine.defaultLayout(for: .below, displays: pair)
        let mislabeled = SavedLayout(position: .left, displays: below.displays)
        let store = ProfileStore(defaults: defaults)
        try store.save(mislabeled)
        XCTAssertThrowsError(try store.layout(for: .left, displays: pair))
    }
}
