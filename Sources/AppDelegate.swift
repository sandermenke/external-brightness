import AppKit
import ApplicationServices
import OSLog

let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "ExternalBrightness", category: "app")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// One key press moves the level by 1/16, like macOS. Option+Shift moves a quarter of that.
    private static let keyStep: Float = 1 / 16

    let dimmer = DisplayDimmer()
    let keyTap = BrightnessKeyTap()
    private let hud = BrightnessHUD()
    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?
    private var reapplyWork: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: "External Brightness")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        dimmer.applyAll()
        observeDisplayChanges()

        keyTap.handler = { [weak self] event in self?.handle(event) ?? false }
        startKeyTap(promptForPermission: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        CGDisplayRestoreColorSyncSettings()
    }

    // MARK: Brightness keys

    /// Starts the key tap, or keeps retrying until Accessibility permission is granted.
    func startKeyTap(promptForPermission: Bool) {
        // "AXTrustedCheckOptionPrompt" is the value of kAXTrustedCheckOptionPrompt, which Swift 6 flags as unsafe.
        let options = ["AXTrustedCheckOptionPrompt": promptForPermission] as CFDictionary
        if AXIsProcessTrustedWithOptions(options), keyTap.start() {
            permissionTimer?.invalidate()
            permissionTimer = nil
            log.notice("Brightness keys active")
            return
        }
        guard permissionTimer == nil else { return }
        log.notice("Waiting for Accessibility permission")
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.startKeyTap(promptForPermission: false) }
        }
    }

    /// Returns true when the key was used here and should not reach macOS.
    private func handle(_ event: BrightnessKeyEvent) -> Bool {
        guard let displayID = targetDisplay() else { return false }
        guard event.isPressed else { return true }

        let step = event.isFineStep ? Self.keyStep / 4 : Self.keyStep
        let change = event.direction == .up ? step : -step
        let level = ((dimmer.level(for: displayID) + change) / step).rounded() * step
        dimmer.setLevel(level, for: displayID)
        hud.show(level: dimmer.level(for: displayID), on: displayID)
        return true
    }

    /// The display under the pointer, or nil to leave the key to macOS
    /// (no external display, or the pointer is on the laptop's own screen).
    private func targetDisplay() -> CGDirectDisplayID? {
        let externals = dimmer.externalDisplays()
        guard let fallback = externals.first else { return nil }
        guard let location = CGEvent(source: nil)?.location else { return fallback.id }

        var displayID: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(location, 1, &displayID, &count) == .success, count > 0 else {
            return fallback.id
        }
        if CGDisplayIsBuiltin(displayID) != 0 { return nil }
        return externals.contains { $0.id == displayID } ? displayID : fallback.id
    }

    // MARK: Display changes

    /// macOS resets gamma on wake and when displays change, so the levels are applied again then.
    private func observeDisplayChanges() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(displaysChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        CGDisplayRegisterReconfigurationCallback(displayReconfigured, nil)
    }

    @objc func displaysChanged() {
        reapplyWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.dimmer.applyAll()
            }
            // Some displays come up in stages, so apply once more a little later.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                MainActor.assumeIsolated { self?.dimmer.applyAll() }
            }
        }
        reapplyWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }
}

private func displayReconfigured(
    display: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags, userInfo: UnsafeMutableRawPointer?
) {
    guard !flags.contains(.beginConfigurationFlag) else { return }
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            (NSApp.delegate as? AppDelegate)?.displaysChanged()
        }
    }
}
