import Foundation
import CoreGraphics
import ColorSync
import ScreenShiftCore

struct DisplayFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// CoreGraphics is the only layer allowed to change hardware configuration.
/// Enumeration and diagnostics never begin a configuration transaction.
struct DisplayService {
    private struct LiveDisplay {
        let id: CGDirectDisplayID
        let snapshot: DisplaySnapshot
    }

    func snapshots() throws -> [DisplaySnapshot] {
        try enumerate().map(\.snapshot)
    }

    func apply(_ layout: SavedLayout) throws {
        // Resolve volatile CG display IDs afresh immediately before every change.
        let live = try enumerate()
        try LayoutEngine.validate(layout, against: live.map(\.snapshot))
        let ids = Dictionary(uniqueKeysWithValues: live.map { ($0.snapshot.uuid, $0.id) })
        var transaction: CGDisplayConfigRef?
        try check(CGBeginDisplayConfiguration(&transaction), operation: "начать изменение")
        guard let transaction else {
            throw DisplayFailure(message: "macOS не создала конфигурацию экранов.")
        }
        var completed = false
        defer { if !completed { CGCancelDisplayConfiguration(transaction) } }
        // Configure the primary first. Coordinates, not resolutions or modes, change.
        let placements = layout.displays.sorted { lhs, rhs in
            (lhs.x == 0 && lhs.y == 0 ? 0 : 1) < (rhs.x == 0 && rhs.y == 0 ? 0 : 1)
        }
        for placement in placements {
            guard let id = ids[placement.uuid] else {
                throw DisplayFailure(message: "Состав экранов изменился. Повтори переключение.")
            }
            try check(CGConfigureDisplayOrigin(transaction, id, placement.x, placement.y),
                      operation: "расположить экран")
        }
        // Completion consumes the transaction, including on failure.
        completed = true
        try check(CGCompleteDisplayConfiguration(transaction, .forSession), operation: "применить расположение")
        let observed = try snapshots()
        guard observed.count == layout.displays.count,
              layout.displays.allSatisfy({ target in
                  observed.contains { $0.uuid == target.uuid && $0.x == target.x && $0.y == target.y }
              }) else {
            throw DisplayFailure(message: "macOS скорректировала расположение экранов. Проверь результат в настройках; предыдущее расположение доступно через «Вернуть предыдущее расположение».")
        }
    }

    private func enumerate() throws -> [LiveDisplay] {
        var count: UInt32 = 0
        try check(CGGetOnlineDisplayList(0, nil, &count), operation: "прочитать экраны")
        guard count > 0 else { throw DisplayFailure(message: "Нет доступных экранов.") }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        try check(CGGetOnlineDisplayList(count, &ids, &count), operation: "прочитать экраны")
        let online = Array(ids.prefix(Int(count)))
        guard !online.contains(where: { CGDisplayIsInMirrorSet($0) != 0 }) else {
            throw DisplayFailure(message: "Отключи видеоповтор в настройках экранов.")
        }
        return try online.filter { CGDisplayIsActive($0) != 0 }.map { id in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
                  let uuidString = CFUUIDCreateString(nil, uuid) else {
                throw DisplayFailure(message: "Не удалось определить постоянный идентификатор экрана.")
            }
            let bounds = CGDisplayBounds(id)
            guard let x = Int32(exactly: bounds.origin.x), let y = Int32(exactly: bounds.origin.y),
                  let width = Int32(exactly: bounds.width), let height = Int32(exactly: bounds.height) else {
                throw DisplayFailure(message: "macOS вернула неподдерживаемые координаты экрана.")
            }
            return LiveDisplay(id: id, snapshot: DisplaySnapshot(
                uuid: uuidString as String, isBuiltin: CGDisplayIsBuiltin(id) != 0,
                x: x, y: y, width: width, height: height))
        }
    }

    private func check(_ error: CGError, operation: String) throws {
        guard error == .success else {
            throw DisplayFailure(message: "Не удалось \(operation). Код macOS: \(error.rawValue).")
        }
    }
}
