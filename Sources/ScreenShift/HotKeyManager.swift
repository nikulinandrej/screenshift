import Carbon
import Foundation
import ScreenShiftCore

/// Carbon registers only these shortcuts; it does not observe other keyboard input.
final class HotKeyManager {
    private var references: [EventHotKeyRef] = []
    private var eventHandler: EventHandlerRef?
    private let onSelection: @MainActor (LayoutPosition) -> Void
    private(set) var failures: [String] = []

    init(onSelection: @escaping @MainActor (LayoutPosition) -> Void) {
        self.onSelection = onSelection
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)
        )
        let result = InstallEventHandler(
            GetApplicationEventTarget(), screenShiftHotKeyHandler, 1, &eventType,
            Unmanaged.passUnretained(self).toOpaque(), &eventHandler
        )
        guard result == noErr else {
            failures.append("Горячие клавиши недоступны (код \(result)).")
            return
        }

        register(key: UInt32(kVK_LeftArrow), id: 1, label: "⌃⌥⌘←")
        register(key: UInt32(kVK_DownArrow), id: 2, label: "⌃⌥⌘↓")
    }

    private func register(key: UInt32, id: UInt32, label: String) {
        var reference: EventHotKeyRef?
        let result = RegisterEventHotKey(
            key, UInt32(controlKey | optionKey | cmdKey),
            EventHotKeyID(signature: 0x53534846, id: id),
            GetApplicationEventTarget(), 0, &reference
        )
        if result == noErr, let reference {
            references.append(reference)
        } else {
            failures.append("Сочетание \(label) недоступно (код \(result)).")
        }
    }

    fileprivate func receive(_ id: EventHotKeyID) {
        guard id.signature == 0x53534846,
              let position: LayoutPosition = id.id == 1 ? .left : (id.id == 2 ? .below : nil)
        else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onSelection(position)
        }
    }

    deinit {
        for reference in references { UnregisterEventHotKey(reference) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

private func screenShiftHotKeyHandler(
    _ nextHandler: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let context else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let result = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
        nil, MemoryLayout<EventHotKeyID>.size, nil, &id
    )
    guard result == noErr else { return result }
    Unmanaged<HotKeyManager>.fromOpaque(context).takeUnretainedValue().receive(id)
    return noErr
}
