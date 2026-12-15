import AppKit
import Carbon.HIToolbox

// A global keyboard shortcut, through Carbon's RegisterEventHotKey.
//
// Written by hand rather than taken from sindresorhus/KeyboardShortcuts because
// this app builds with plain swiftc (scripts/build.sh), not SwiftPM, and that
// package needs SwiftPM's resource bundles (Bundle.module) for its recorder's
// strings. RegisterEventHotKey is still how macOS does app-wide shortcuts that
// work in any app without the Accessibility permission, which this app avoids.

/// A key with modifiers, as the person recorded it.
struct Shortcut: Codable, Equatable {
    var keyCode: UInt16
    /// NSEvent.ModifierFlags' raw value: only ⌃ ⌥ ⇧ ⌘.
    var modifiers: UInt
    /// The key as it's shown, from the keyboard layout when it was recorded.
    var key: String

    static let `default` = Shortcut(keyCode: UInt16(kVK_Space), modifiers: NSEvent.ModifierFlags.option.rawValue, key: "Space")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    /// As macOS writes shortcuts: ⌃⌥⇧⌘ then the key.
    var description: String {
        var out = ""
        if flags.contains(.control) { out += "⌃" }
        if flags.contains(.option) { out += "⌥" }
        if flags.contains(.shift) { out += "⇧" }
        if flags.contains(.command) { out += "⌘" }
        return out + key
    }

    var carbonModifiers: UInt32 {
        var out: UInt32 = 0
        if flags.contains(.control) { out |= UInt32(controlKey) }
        if flags.contains(.option) { out |= UInt32(optionKey) }
        if flags.contains(.shift) { out |= UInt32(shiftKey) }
        if flags.contains(.command) { out |= UInt32(cmdKey) }
        return out
    }

    /// A key press as a shortcut, or nil when it can't be one: a plain letter
    /// would fire while typing, so it needs ⌃, ⌥ or ⌘ unless it's a function key.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        let functionKey = Self.functionKeys[Int(event.keyCode)] != nil
        guard functionKey || !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        let key = Self.names[Int(event.keyCode)] ?? Self.functionKeys[Int(event.keyCode)]
            ?? event.charactersIgnoringModifiers?.uppercased() ?? ""
        guard !key.isEmpty else { return nil }
        self.init(keyCode: event.keyCode, modifiers: flags.rawValue, key: key)
    }

    init(keyCode: UInt16, modifiers: UInt, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    private static let names: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]
    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18",
        kVK_F19: "F19", kVK_F20: "F20",
    ]
}

/// One registered global shortcut. It stays registered until `unregister()`.
@MainActor
final class HotKey {
    private var ref: EventHotKeyRef?
    private let id: UInt32

    private static var handler: EventHandlerRef?
    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1

    /// Registers `shortcut`, or returns nil when macOS refuses it (another app
    /// holds it).
    init?(_ shortcut: Shortcut, action: @escaping () -> Void) {
        Self.installHandler()
        id = Self.nextID
        Self.nextID += 1
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x4149_4163), id: id) // 'AIAc'
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return nil }
        self.ref = ref
        Self.actions[id] = action
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Self.actions[id] = nil
    }

    private static func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKey = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard status == noErr else { return status }
            let id = hotKey.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.actions[id]?() } }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
