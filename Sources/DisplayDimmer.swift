import AppKit

/// An external display that can be dimmed.
struct ExternalDisplay {
    let id: CGDirectDisplayID
    let name: String
}

/// Dims external displays in software by scaling their gamma curve.
///
/// The monitor's own settings are never touched. Levels are stored per monitor
/// (vendor, model and serial number), so they survive reconnects and restarts.
/// macOS restores the original gamma as soon as the app quits.
@MainActor
final class DisplayDimmer {
    /// Lowest output, as a fraction of full white, so the screen never goes black.
    static let minimumOutput: Float = 0.15

    private let defaults = UserDefaults.standard

    /// All active displays except the laptop's built-in one.
    func externalDisplays() -> [ExternalDisplay] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count))
            .filter { CGDisplayIsBuiltin($0) == 0 }
            .map { ExternalDisplay(id: $0, name: Self.screen(for: $0)?.localizedName ?? "Display \($0)") }
    }

    static func screen(for id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }

    /// The level for a display, from 0 (dimmest) to 1 (normal).
    func level(for id: CGDirectDisplayID) -> Float {
        let key = defaultsKey(for: id)
        return defaults.object(forKey: key) == nil ? 1 : defaults.float(forKey: key)
    }

    func setLevel(_ level: Float, for id: CGDirectDisplayID) {
        defaults.set(min(1, max(0, level)), forKey: defaultsKey(for: id))
        applyAll()
    }

    /// Applies the stored levels to every external display.
    func applyAll() {
        let displays = externalDisplays()
        // With nothing dimmed, hand control back to ColorSync so any calibration stays intact.
        if displays.allSatisfy({ level(for: $0.id) >= 1 }) {
            CGDisplayRestoreColorSyncSettings()
            return
        }
        for display in displays {
            let output = Self.minimumOutput + (1 - Self.minimumOutput) * level(for: display.id)
            CGSetDisplayTransferByFormula(display.id, 0, output, 1, 0, output, 1, 0, output, 1)
        }
    }

    private func defaultsKey(for id: CGDirectDisplayID) -> String {
        "level-\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
    }
}
