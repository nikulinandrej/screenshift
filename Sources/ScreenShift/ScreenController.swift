import AppKit
import ScreenShiftCore

@MainActor
final class ScreenController {
    var onChange: (() -> Void)?
    private(set) var position: LayoutPosition?
    private(set) var availabilityMessage: String?
    private(set) var savedPositions: Set<LayoutPosition> = []
    var canSwitch: Bool { availabilityMessage == nil }
    var canUndo: Bool {
        guard canSwitch, let previous, let current = try? service.snapshots() else { return false }
        return (try? LayoutEngine.validate(previous, against: current)) != nil
    }

    private let service = DisplayService()
    private let store: ProfileStore
    private var previous: SavedLayout?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var refreshTask: DispatchWorkItem?

    init(defaults: UserDefaults = .standard) {
        store = ProfileStore(defaults: defaults)
        refresh()
        observe(NSApplication.didChangeScreenParametersNotification, center: .default)
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter)
        observe(NSWorkspace.screensDidWakeNotification, center: NSWorkspace.shared.notificationCenter)
    }

    deinit {
        refreshTask?.cancel()
        for (center, observer) in observers { center.removeObserver(observer) }
    }

    func refresh() {
        do {
            let displays = try service.snapshots()
            try LayoutEngine.validateDisplays(displays)
            position = LayoutEngine.inferredPosition(displays)
            availabilityMessage = nil
            // Profile corruption should not prevent opening the menu or recovery.
            savedPositions = (try? store.savedPositions(displays: displays)) ?? []
            if let previous, (try? LayoutEngine.validate(previous, against: displays)) == nil {
                self.previous = nil
            }
        } catch {
            position = nil
            savedPositions = []
            availabilityMessage = error.localizedDescription
            previous = nil
        }
        onChange?()
    }

    func toggle() throws {
        refresh()
        try switchTo(position == .left ? .below : .left)
    }

    func switchTo(_ position: LayoutPosition) throws {
        let displays = try service.snapshots()
        try LayoutEngine.validateDisplays(displays)
        let target = try store.layout(for: position, displays: displays)
            ?? LayoutEngine.defaultLayout(for: position, displays: displays)
        try LayoutEngine.validate(target, against: displays)
        // Re-selecting the active profile must not discard the useful undo target.
        if target.displays.allSatisfy({ placement in
            displays.contains { $0.uuid == placement.uuid && $0.x == placement.x && $0.y == placement.y }
        }) {
            refresh()
            return
        }
        let prior = snapshotLayout(displays)
        // Keep undo even if macOS reports a failure after committing a transaction.
        previous = prior
        defer { refresh() }
        try service.apply(target)
    }

    func saveCurrent(as position: LayoutPosition) throws {
        let layout = try LayoutEngine.capture(as: position, displays: service.snapshots())
        try store.save(layout)
        refresh()
    }

    func resetSavedLayouts() throws {
        try store.reset(displays: service.snapshots())
        refresh()
    }

    func resetAllSavedLayouts() {
        store.resetAllProfiles()
        refresh()
    }

    func undo() throws {
        guard let previous else {
            throw DisplayFailure(message: "Нет предыдущего расположения для восстановления.")
        }
        let current = try service.snapshots()
        try LayoutEngine.validate(previous, against: current)
        defer { refresh() }
        try service.apply(previous)
        self.previous = nil
    }

    private func snapshotLayout(_ displays: [DisplaySnapshot]) -> SavedLayout {
        SavedLayout(position: LayoutEngine.inferredPosition(displays) ?? .left,
                    displays: displays.map {
            DisplayPlacement(uuid: $0.uuid, x: $0.x, y: $0.y, width: $0.width, height: $0.height)
        })
    }

    private func observe(_ name: Notification.Name, center: NotificationCenter) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            // Reconnection can emit several intermediate display configurations.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshTask?.cancel()
                let task = DispatchWorkItem { [weak self] in self?.refresh() }
                self.refreshTask = task
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: task)
            }
        }
        observers.append((center, observer))
    }
}
