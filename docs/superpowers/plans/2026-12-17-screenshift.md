# ScreenShift Implementation Plan

**Goal:** Deliver a working native menu-bar utility and its source in a new GitHub repository.

**Architecture:** ScreenShiftCore owns pure layout calculation, matching and profile persistence. ScreenShift wraps CoreGraphics with a main-thread controller and presents an AppKit status item. Shell scripts create the signed app bundle and distribution ZIP.

**Tech Stack:** Swift 5.9+, AppKit, CoreGraphics, Carbon hotkeys, Swift Package Manager.

**Spec:** ../specs/2026-12-17-screenshift-design.md

## Constraints and review focus

- macOS 13+, no third-party runtime dependencies. Russian UI.
- No live display changes during development or on startup/reconnect.
- Treat display UUIDs as identity; reject duplicate/missing displays and stale dimensions.
- Work in logical display coordinates, including Retina scaling and negative origins.
- CoreGraphics transactions cancel on failure; expose errors rather than claiming success.
- Avoid silent overwrite of invalid settings; preserve unavailable display-pair profiles.

## Tasks

- [x] Core: `Sources/ScreenShiftCore/Layout.swift`, `ProfileStore.swift`, tests. Verify left/below geometry, current position inference, swapped IDs, odd widths, rejected setups, stale dimensions, saved profiles, corrupt storage.
- [x] Native integration: `DisplayService.swift`, `ScreenController.swift`, `main.swift`. Enumerate active displays, apply validated origins, debounce notifications, keep undo and profile state. Read-only diagnostic and UI smoke mode.
- [x] Interface: `AppDelegate.swift`, `StatusIcon.swift`, `HotKeyManager.swift`. Toggle, explicit menu actions, saved layout actions, errors and nonmodal confirmation, availability/accessibility labels.
- [x] Packaging: `scripts/build-app.sh`, `Resources/Info.plist`, README, CI. Build universal .app, verify signature and ZIP.
- [ ] Final review and delivery: run tests/build/diagnostics; independent review; create private GitHub repository, push exact source tree, verify remote files and provide local downloadable app.
