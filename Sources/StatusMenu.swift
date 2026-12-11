import AppKit
import ServiceManagement

/// The menu bar menu: a brightness slider per external display, plus settings.
extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let displays = dimmer.externalDisplays()
        if displays.isEmpty {
            menu.addItem(label("No external display"))
        }
        for display in displays {
            menu.addItem(label(display.name))
            let item = NSMenuItem()
            item.view = sliderView(for: display.id)
            menu.addItem(item)
        }
        menu.addItem(.separator())

        if !keyTap.isRunning {
            menu.addItem(action("Enable Brightness Keys…", #selector(openAccessibilitySettings)))
        }
        let openAtLogin = action("Open at Login", #selector(toggleOpenAtLogin))
        openAtLogin.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(openAtLogin)
        menu.addItem(.separator())
        menu.addItem(action("Quit External Brightness", #selector(NSApplication.terminate(_:)),
                            key: "q", target: NSApp))
    }

    private func label(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector, key: String = "",
                        target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    private func sliderView(for displayID: CGDirectDisplayID) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 30))

        let dimIcon = NSImageView(frame: NSRect(x: 14, y: 7, width: 16, height: 16))
        dimIcon.image = NSImage(systemSymbolName: "sun.min", accessibilityDescription: nil)
        dimIcon.contentTintColor = .secondaryLabelColor

        let brightIcon = NSImageView(frame: NSRect(x: 230, y: 7, width: 16, height: 16))
        brightIcon.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: nil)
        brightIcon.contentTintColor = .secondaryLabelColor

        let slider = NSSlider(value: Double(dimmer.level(for: displayID)), minValue: 0, maxValue: 1,
                              target: self, action: #selector(sliderMoved(_:)))
        slider.frame = NSRect(x: 36, y: 5, width: 188, height: 20)
        slider.isContinuous = true
        slider.tag = Int(displayID)

        [dimIcon, slider, brightIcon].forEach(view.addSubview)
        return view
    }

    @objc private func sliderMoved(_ sender: NSSlider) {
        dimmer.setLevel(Float(sender.doubleValue), for: CGDirectDisplayID(sender.tag))
    }

    @objc private func openAccessibilitySettings() {
        startKeyTap(promptForPermission: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleOpenAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't change Open at Login"
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
