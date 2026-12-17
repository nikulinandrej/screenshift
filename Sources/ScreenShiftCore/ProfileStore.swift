import Foundation

public final class ProfileStore {
    static let storageKey = "ScreenShift.profiles.v1"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    public func layout(for position: LayoutPosition, displays: [DisplaySnapshot]) throws -> SavedLayout? {
        try LayoutEngine.validateDisplays(displays)
        guard let layout = try read().profiles[pairKey(displays.map(\.uuid))]?[position.rawValue] else { return nil }
        try LayoutEngine.validate(layout, against: displays)
        let arranged = displays.map { current -> DisplaySnapshot in
            let placement = layout.displays.first { $0.uuid == current.uuid }!
            return DisplaySnapshot(uuid: current.uuid, isBuiltin: current.isBuiltin,
                                   x: placement.x, y: placement.y, width: placement.width, height: placement.height)
        }
        guard layout.position == position, LayoutEngine.inferredPosition(arranged) == position else {
            throw LayoutError.corruptProfiles
        }
        return layout
    }
    public func save(_ layout: SavedLayout) throws {
        try LayoutEngine.validateGeometry(layout.displays)
        var index = try read()
        let key = pairKey(layout.displays.map(\.uuid))
        index.profiles[key, default: [:]][layout.position.rawValue] = layout
        try write(index)
    }
    public func reset(displays: [DisplaySnapshot]) throws {
        try LayoutEngine.validateDisplays(displays)
        var index = try read()
        index.profiles.removeValue(forKey: pairKey(displays.map(\.uuid)))
        try write(index)
    }
    public func savedPositions(displays: [DisplaySnapshot]) throws -> Set<LayoutPosition> {
        try LayoutEngine.validateDisplays(displays)
        let entries = try read().profiles[pairKey(displays.map(\.uuid))] ?? [:]
        return Set(entries.keys.compactMap(LayoutPosition.init(rawValue:)))
    }
    public func resetAllProfiles() { defaults.removeObject(forKey: Self.storageKey) }

    private struct Index: Codable {
        var version = 1
        var profiles: [String: [String: SavedLayout]] = [:]
    }
    private func pairKey(_ uuids: [String]) -> String {
        // Length prefixes avoid collisions even if an identifier contains separators.
        uuids.sorted().map { "\($0.utf8.count):\($0)" }.joined()
    }
    private func read() throws -> Index {
        guard let value = defaults.object(forKey: Self.storageKey) else { return Index() }
        guard let data = value as? Data, let index = try? JSONDecoder().decode(Index.self, from: data), index.version == 1 else {
            throw LayoutError.corruptProfiles
        }
        for (pair, profiles) in index.profiles {
            for (position, layout) in profiles {
                guard position == layout.position.rawValue, pair == pairKey(layout.displays.map(\.uuid)),
                      (try? LayoutEngine.validateGeometry(layout.displays)) != nil else {
                    throw LayoutError.corruptProfiles
                }
            }
        }
        return index
    }
    private func write(_ index: Index) throws {
        defaults.set(try JSONEncoder().encode(index), forKey: Self.storageKey)
    }
}
