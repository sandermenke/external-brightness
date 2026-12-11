import AppKit

/// A press or release of one of the keyboard's brightness keys.
struct BrightnessKeyEvent: Sendable {
    enum Direction: Sendable { case up, down }

    let direction: Direction
    /// False when the key is released.
    let isPressed: Bool
    /// Option+Shift held: step in smaller increments, like macOS does.
    let isFineStep: Bool
}

/// Watches the brightness keys system-wide and lets a handler swallow them.
///
/// Requires Accessibility permission. Brightness keys arrive in one of two forms,
/// depending on the keyboard and macOS version:
/// - a regular key press with key code 144 (up) or 145 (down), which is what
///   the Magic Keyboard sends on recent macOS;
/// - a "system defined" media key event (NX_KEYTYPE_BRIGHTNESS_UP / DOWN).
@MainActor
final class BrightnessKeyTap {
    /// Called for every brightness key event. Return true to swallow the event.
    var handler: ((BrightnessKeyEvent) -> Bool)?

    fileprivate var port: CFMachPort?
    var isRunning: Bool { port != nil }

    /// Starts listening. Returns false when Accessibility permission is missing.
    func start() -> Bool {
        if isRunning { return true }
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)
            | (CGEventMask(1) << MediaKey.systemDefinedEventType)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        port = tap
        return true
    }

    fileprivate func reenable() {
        if let port { CGEvent.tapEnable(tap: port, enable: true) }
    }
}

// MARK: - Event parsing

private enum KeyCode {
    static let brightnessUp: Int64 = 144
    static let brightnessDown: Int64 = 145
}

private enum MediaKey {
    static let systemDefinedEventType: UInt32 = 14   // NX_SYSDEFINED
    static let auxControlButtonsSubtype: Int16 = 8   // NX_SUBTYPE_AUX_CONTROL_BUTTONS
    static let brightnessUp = 2                      // NX_KEYTYPE_BRIGHTNESS_UP
    static let brightnessDown = 3                    // NX_KEYTYPE_BRIGHTNESS_DOWN
    static let keyDownState = 0xA
}

private extension BrightnessKeyEvent {
    init?(_ event: CGEvent, type: CGEventType) {
        let isFineStep = event.flags.contains([.maskAlternate, .maskShift])

        if type == .keyDown || type == .keyUp {
            switch event.getIntegerValueField(.keyboardEventKeycode) {
            case KeyCode.brightnessUp: direction = .up
            case KeyCode.brightnessDown: direction = .down
            default: return nil
            }
            isPressed = type == .keyDown
            self.isFineStep = isFineStep
            return
        }

        guard type.rawValue == MediaKey.systemDefinedEventType,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == MediaKey.auxControlButtonsSubtype
        else { return nil }

        let data = nsEvent.data1
        switch (data & 0xFFFF_0000) >> 16 {
        case MediaKey.brightnessUp: direction = .up
        case MediaKey.brightnessDown: direction = .down
        default: return nil
        }
        isPressed = (data & 0xFF00) >> 8 == MediaKey.keyDownState
        self.isFineStep = isFineStep
    }
}

// MARK: - Event tap callback

private func eventTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    let passThrough = Unmanaged.passUnretained(event)
    guard let refcon else { return passThrough }
    let tapAddress = UInt(bitPattern: refcon)

    // macOS switches a tap off when it is too slow once; switch it straight back on.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { BrightnessKeyTap.from(tapAddress).reenable() }
        return passThrough
    }

    guard let keyEvent = BrightnessKeyEvent(event, type: type) else { return passThrough }
    // Event taps added to the main run loop are called on the main thread.
    let swallow = MainActor.assumeIsolated {
        BrightnessKeyTap.from(tapAddress).handler?(keyEvent) ?? false
    }
    return swallow ? nil : passThrough
}

private extension BrightnessKeyTap {
    static func from(_ address: UInt) -> BrightnessKeyTap {
        Unmanaged<BrightnessKeyTap>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue()
    }
}
