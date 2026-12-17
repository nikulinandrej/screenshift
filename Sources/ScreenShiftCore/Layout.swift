import Foundation

public enum LayoutPosition: String, Codable, CaseIterable {
    case left, below
    public var title: String { self == .left ? "MacBook слева" : "MacBook снизу" }
}

public struct DisplaySnapshot: Equatable {
    public let uuid: String
    public let isBuiltin: Bool
    public let x, y, width, height: Int32
    public init(uuid: String, isBuiltin: Bool, x: Int32, y: Int32, width: Int32, height: Int32) {
        self.uuid = uuid; self.isBuiltin = isBuiltin; self.x = x; self.y = y
        self.width = width; self.height = height
    }
}

public struct DisplayPlacement: Codable, Equatable {
    public let uuid: String
    public let x, y, width, height: Int32
    public init(uuid: String, x: Int32, y: Int32, width: Int32, height: Int32) {
        self.uuid = uuid; self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct SavedLayout: Codable, Equatable {
    public let position: LayoutPosition
    public let displays: [DisplayPlacement]
    public init(position: LayoutPosition, displays: [DisplayPlacement]) {
        self.position = position; self.displays = displays
    }
}

public enum LayoutEngine {
    public static func validateDisplays(_ displays: [DisplaySnapshot]) throws {
        guard displays.count == 2, displays.filter({ $0.isBuiltin }).count == 1,
              Set(displays.map(\.uuid)).count == 2,
              displays.allSatisfy({ !$0.uuid.isEmpty && $0.width > 0 && $0.height > 0 }) else {
            throw LayoutError.unsupportedDisplays
        }
        guard displays.filter({ $0.x == 0 && $0.y == 0 }).count == 1 else {
            throw LayoutError.invalidGeometry
        }
    }
    public static func defaultLayout(for position: LayoutPosition, displays: [DisplaySnapshot]) throws -> SavedLayout {
        try validateDisplays(displays)
        let laptop = displays.first(where: \.isBuiltin)!
        let monitor = displays.first(where: { !$0.isBuiltin })!
        let x = position == .left ? -laptop.width : (monitor.width - laptop.width) / 2
        let y = position == .left ? (monitor.height - laptop.height) / 2 : monitor.height
        return SavedLayout(position: position, displays: [
            DisplayPlacement(uuid: laptop.uuid, x: x, y: y, width: laptop.width, height: laptop.height),
            DisplayPlacement(uuid: monitor.uuid, x: 0, y: 0, width: monitor.width, height: monitor.height)
        ])
    }
    public static func capture(as position: LayoutPosition, displays: [DisplaySnapshot]) throws -> SavedLayout {
        try validateDisplays(displays)
        guard inferredPosition(displays) == position else { throw LayoutError.wrongPosition(position) }
        return SavedLayout(position: position, displays: displays.map {
            DisplayPlacement(uuid: $0.uuid, x: $0.x, y: $0.y, width: $0.width, height: $0.height)
        })
    }
    public static func validate(_ layout: SavedLayout, against displays: [DisplaySnapshot]) throws {
        try validateDisplays(displays)
        try validateGeometry(layout.displays)
        guard Set(layout.displays.map(\.uuid)) == Set(displays.map(\.uuid)) else {
            throw LayoutError.differentDisplays
        }
        for placement in layout.displays {
            guard let current = displays.first(where: { $0.uuid == placement.uuid }),
                  current.width == placement.width, current.height == placement.height else {
                throw LayoutError.changedDimensions
            }
        }
    }
    public static func inferredPosition(_ displays: [DisplaySnapshot]) -> LayoutPosition? {
        guard (try? validateDisplays(displays)) != nil,
              let laptop = displays.first(where: \.isBuiltin),
              let monitor = displays.first(where: { !$0.isBuiltin }) else { return nil }
        let a = Rect(x: laptop.x, y: laptop.y, width: laptop.width, height: laptop.height)
        let b = Rect(x: monitor.x, y: monitor.y, width: monitor.width, height: monitor.height)
        if a.right == b.x && a.verticalOverlap(b) > 0 { return .left }
        if a.y == b.bottom && a.horizontalOverlap(b) > 0 { return .below }
        return nil
    }

    static func validateGeometry(_ placements: [DisplayPlacement]) throws {
        guard placements.count == 2, Set(placements.map(\.uuid)).count == 2,
              placements.allSatisfy({ !$0.uuid.isEmpty && $0.width > 0 && $0.height > 0 }),
              placements.filter({ $0.x == 0 && $0.y == 0 }).count == 1 else {
            throw LayoutError.invalidGeometry
        }
        let a = Rect(placements[0]), b = Rect(placements[1])
        let sideBySide = (a.right == b.x || b.right == a.x) && a.verticalOverlap(b) > 0
        let stacked = (a.bottom == b.y || b.bottom == a.y) && a.horizontalOverlap(b) > 0
        guard sideBySide || stacked else { throw LayoutError.invalidGeometry }
    }

    // Wider intermediates keep malformed persisted coordinates from overflowing.
    private struct Rect {
        let x, y, right, bottom: Int64
        init(x: Int32, y: Int32, width: Int32, height: Int32) {
            self.x = Int64(x); self.y = Int64(y)
            right = Int64(x) + Int64(width); bottom = Int64(y) + Int64(height)
        }
        init(_ value: DisplayPlacement) {
            self.init(x: value.x, y: value.y, width: value.width, height: value.height)
        }
        func verticalOverlap(_ other: Rect) -> Int64 { min(bottom, other.bottom) - max(y, other.y) }
        func horizontalOverlap(_ other: Rect) -> Int64 { min(right, other.right) - max(x, other.x) }
    }
}

public enum LayoutError: LocalizedError {
    case unsupportedDisplays, invalidGeometry, differentDisplays, changedDimensions, corruptProfiles
    case wrongPosition(LayoutPosition)
    public var errorDescription: String? {
        switch self {
        case .unsupportedDisplays: return "Нужны открытый MacBook и один внешний монитор."
        case .invalidGeometry: return "Экраны должны соприкасаться общей стороной, без перекрытия, с одним основным экраном."
        case .differentDisplays: return "Эта раскладка сохранена для другой пары экранов."
        case .changedDimensions: return "Масштаб или разрешение экранов изменились. Сохраните раскладку заново или сбросьте сохранённые раскладки."
        case .corruptProfiles: return "Не удалось прочитать сохранённые раскладки. Их данные повреждены или созданы несовместимой версией."
        case .wrongPosition(let position): return "Сначала расположите экраны как «\(position.title)» в настройках macOS, затем сохраните раскладку."
        }
    }
}
