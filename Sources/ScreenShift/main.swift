import AppKit
import ScreenShiftCore

// Diagnostic mode is deliberately read-only and omits display identifiers.
if CommandLine.arguments.contains("--diagnose") {
    do {
        let displays = try DisplayService().snapshots()
        let supported = (try? LayoutEngine.validateDisplays(displays)) != nil
        print("Active displays: \(displays.count)")
        print("Supported MacBook + external setup: \(supported)")
        print("Observed position: \(LayoutEngine.inferredPosition(displays)?.rawValue ?? "other")")
        print("Display configuration was not changed.")
        exit(0)
    } catch {
        print("Display configuration unavailable: \(error.localizedDescription)")
        print("Display configuration was not changed.")
        exit(0)
    }
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)
    if let identifier = Bundle.main.bundleIdentifier,
       NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
        exit(0)
    }
    let controller = ScreenController()
    let delegate = AppDelegate(controller: controller)
    application.delegate = delegate
    if CommandLine.arguments.contains("--smoke-test") {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            print("ScreenShift status-item smoke test completed; no layout action requested.")
            application.terminate(nil)
        }
    }
    withExtendedLifetime(delegate) { application.run() }
}
