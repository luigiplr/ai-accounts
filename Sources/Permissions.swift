import AppKit

/// macOS's App Management permission (Privacy & Security → App Management) guards
/// changes to other developers' apps. Setting the badge on an account's copy of
/// Claude.app is such a change. There's no API to read the setting, so this tries
/// the real thing on a throwaway clone and reports whether the badge stuck.
enum AppManagement {
    enum State: Equatable { case unknown, checking, allowed, blocked }

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")!

    static func check() async -> State {
        guard let claude = Paths.claudeApp else { return .unknown }
        let probe = Paths.instances.appending(path: ".probe-\(UUID().uuidString).app", directoryHint: .isDirectory)
        let fm = FileManager.default
        // copyItem clones on APFS, so this is quick and takes no real space.
        let copied = await Task.detached(priority: .userInitiated) { () -> Bool in
            do {
                try fm.createDirectory(at: Paths.instances, withIntermediateDirectories: true)
                try fm.copyItem(at: claude, to: probe)
                return true
            } catch { return false }
        }.value
        guard copied else { return .unknown }
        let icon = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { r in
            NSColor.systemOrange.setFill(); r.fill(); return true
        }
        let ok = NSWorkspace.shared.setIcon(icon, forFile: probe.path)
            && fm.fileExists(atPath: probe.appending(path: "Icon\r").path)
        await Task.detached { try? fm.removeItem(at: probe) }.value
        return ok ? .allowed : .blocked
    }
}
