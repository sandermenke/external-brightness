import AppKit

/// The on-screen brightness indicator, shown briefly after each key press.
@MainActor
final class BrightnessHUD {
    private static let size = NSSize(width: 200, height: 200)
    private static let visibleDuration: TimeInterval = 1.3
    private static let fadeDuration: TimeInterval = 0.35

    private var panel: NSPanel?
    private let bar = LevelBar(frame: NSRect(x: 28, y: 30, width: 144, height: 7))
    private var generation = 0

    func show(level: Float, on displayID: CGDirectDisplayID) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        bar.value = CGFloat(level)

        if let screen = DisplayDimmer.screen(for: displayID) ?? NSScreen.main {
            panel.setFrameOrigin(NSPoint(x: screen.frame.midX - Self.size.width / 2,
                                         y: screen.frame.minY + 140))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        generation += 1
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleDuration) { [weak self] in
            MainActor.assumeIsolated { self?.fadeOut(ifStill: current) }
        }
    }

    private func fadeOut(ifStill current: Int) {
        guard generation == current, let panel else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == current else { return }
                self.panel?.orderOut(nil)
            }
        })
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.overlayWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.size))
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 22
        background.layer?.masksToBounds = true

        let icon = NSImageView(frame: NSRect(x: 50, y: 62, width: 100, height: 100))
        icon.image = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "Brightness")?
            .withSymbolConfiguration(.init(pointSize: 70, weight: .regular))
        icon.contentTintColor = .labelColor
        icon.imageScaling = .scaleNone

        background.addSubview(icon)
        background.addSubview(bar)
        panel.contentView = background
        return panel
    }
}

/// A rounded horizontal level bar.
private final class LevelBar: NSView {
    var value: CGFloat = 1 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.labelColor.withAlphaComponent(0.2).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()

        guard value > 0 else { return }
        var filled = bounds
        filled.size.width = max(bounds.height, bounds.width * value)
        NSColor.labelColor.setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }
}
