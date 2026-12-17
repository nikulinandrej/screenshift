import AppKit
import ScreenShiftCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller: ScreenController
    private var statusItem: NSStatusItem?
    private var hotKeys: HotKeyManager?
    private var popover: NSPopover?
    private var dismissWork: DispatchWorkItem?

    init(controller: ScreenController) {
        self.controller = controller
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        controller.onChange = { [weak self] in self?.updateStatus() }
        controller.refresh()
        hotKeys = HotKeyManager { [weak self] position in self?.select(position) }
        updateStatus()

        let smokeTest = CommandLine.arguments.contains("--smoke-test")
        if !smokeTest, !UserDefaults.standard.bool(forKey: "ScreenShift.didShowWelcome") {
            UserDefaults.standard.set(true, forKey: "ScreenShift.didShowWelcome")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.showMessage(
                    "Клик — сменить расположение\nПравый клик — открыть меню\n⌃⌥⌘← — слева · ⌃⌥⌘↓ — снизу",
                    duration: 9
                )
            }
        }
    }

    private func updateStatus() {
        guard let button = statusItem?.button else { return }
        button.image = StatusIcon.image(position: controller.position, available: controller.canSwitch)
        let state = controller.availabilityMessage ?? controller.position?.title ?? "Другое расположение"
        button.toolTip = "ScreenShift · \(state)\nКлик — переключить · Правый клик — меню"
        button.setAccessibilityLabel("ScreenShift: \(state)")
        button.setAccessibilityHelp("Нажмите для переключения. Правый клик открывает меню раскладок.")
    }

    @objc private func statusClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.option) == true || !controller.canSwitch {
            openMenu()
        } else {
            perform { try controller.toggle() }
        }
    }

    private func openMenu() {
        dismissPopover()
        controller.refresh()
        guard let statusItem else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        add("ScreenShift", to: menu, enabled: false)
        if let reason = controller.availabilityMessage {
            add(reason, to: menu, enabled: false)
        } else {
            add("Сейчас: \(controller.position?.title ?? "другое расположение")", to: menu, enabled: false)
        }
        menu.addItem(.separator())
        for position in LayoutPosition.allCases {
            let shortcut = position == .left ? "⌃⌥⌘←" : "⌃⌥⌘↓"
            let saved = controller.savedPositions.contains(position) ? " · сохранено" : ""
            let item = add("\(position.title)\(saved)    \(shortcut)", to: menu,
                           action: #selector(selectFromMenu), enabled: controller.canSwitch)
            item.representedObject = position.rawValue
            item.state = controller.position == position ? .on : .off
        }
        add("Вернуть предыдущее расположение", to: menu, action: #selector(undo), enabled: controller.canUndo)
        menu.addItem(.separator())

        let saveItem = add("Запомнить текущее расположение как…", to: menu, enabled: controller.canSwitch)
        let saveMenu = NSMenu()
        saveMenu.autoenablesItems = false
        for position in LayoutPosition.allCases {
            let item = add(position.title, to: saveMenu, action: #selector(saveFromMenu),
                           enabled: controller.canSwitch && controller.position == position)
            item.representedObject = position.rawValue
        }
        saveItem.submenu = saveMenu
        add("Сбросить сохранённые раскладки", to: menu, action: #selector(reset), enabled: controller.canSwitch)
        add("Удалить все сохранённые раскладки…", to: menu, action: #selector(resetAll))
        menu.addItem(.separator())
        for message in hotKeys?.failures ?? [] { add(message, to: menu, enabled: false) }
        add("Как пользоваться", to: menu, action: #selector(showHelp))
        add("Открыть настройки дисплеев…", to: menu, action: #selector(openDisplaySettings))
        menu.addItem(.separator())
        add("Завершить ScreenShift", to: menu, action: #selector(quit))

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @discardableResult
    private func add(_ title: String, to menu: NSMenu, action: Selector? = nil, enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
        return item
    }

    @objc private func selectFromMenu(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let position = LayoutPosition(rawValue: raw) else { return }
        select(position)
    }

    private func select(_ position: LayoutPosition) {
        perform { try controller.switchTo(position) }
    }

    @objc private func saveFromMenu(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let position = LayoutPosition(rawValue: raw) else { return }
        perform(message: "Раскладка сохранена: \(position.title)") { try controller.saveCurrent(as: position) }
    }

    @objc private func undo() { perform { try controller.undo() } }

    @objc private func reset() {
        perform(message: "Для этой пары экранов восстановлены стандартные раскладки") {
            try controller.resetSavedLayouts()
        }
    }

    @objc private func resetAll() {
        dismissPopover()
        let alert = NSAlert()
        alert.messageText = "Удалить все сохранённые раскладки?"
        alert.informativeText = "Будут удалены раскладки для всех мониторов. Их можно сохранить заново. Текущее расположение экранов не изменится."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Отмена")
        alert.addButton(withTitle: "Удалить раскладки")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        controller.resetAllSavedLayouts()
        updateStatus()
        showMessage("Сохранённые раскладки удалены")
    }

    private func perform(message: String? = nil, _ operation: () throws -> Void) {
        dismissPopover()
        do {
            try operation()
            updateStatus()
            showMessage(message ?? controller.position?.title ?? "Расположение изменено")
        } catch {
            controller.refresh()
            updateStatus()
            let alert = NSAlert()
            alert.messageText = "Не удалось выполнить действие"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Понятно")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func showHelp() {
        showMessage(
            "Клик по значку — сменить расположение\nПравый клик или ⌥-клик — меню\n⌃⌥⌘← — MacBook слева\n⌃⌥⌘↓ — MacBook снизу\n\nДля точного выравнивания настройте экраны\nв macOS и запомните раскладку через меню.",
            duration: 15
        )
    }

    private func showMessage(_ text: String, duration: TimeInterval = 2.5) {
        dismissPopover()
        guard let button = statusItem?.button, button.window != nil else { return }
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 13)
        label.textColor = .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        let content = NSViewController()
        content.view = NSView()
        content.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: content.view.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: content.view.trailingAnchor, constant: -16),
            label.topAnchor.constraint(equalTo: content.view.topAnchor, constant: 14),
            label.bottomAnchor.constraint(equalTo: content.view.bottomAnchor, constant: -14),
            label.widthAnchor.constraint(equalToConstant: 300)
        ])
        content.view.layoutSubtreeIfNeeded()
        content.preferredContentSize = content.view.fittingSize
        let message = NSPopover()
        message.behavior = .transient
        message.contentViewController = content
        popover = message
        message.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let dismiss = DispatchWorkItem { [weak self] in self?.dismissPopover() }
        dismissWork = dismiss
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: dismiss)
    }

    private func dismissPopover() {
        dismissWork?.cancel()
        dismissWork = nil
        popover?.close()
        popover = nil
    }

    @objc private func openDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        dismissPopover()
        hotKeys = nil
        controller.onChange = nil
    }
}
