import AppKit

/// Reads and edits the Dock's tiles through its own preferences (com.apple.dock),
/// the same place System Settings and `dockutil` write, then restarts the Dock.
enum Dock {
    private static let domain = "com.apple.dock" as CFString
    private static let apps = "persistent-apps", others = "persistent-others"

    private static func tiles(_ key: String) -> [[String: Any]] {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString, domain) as? [[String: Any]] ?? []
    }

    private static func set(_ key: String, _ value: [[String: Any]]) {
        CFPreferencesSetAppValue(key as CFString, value as CFArray, domain)
    }

    /// A tile's path, from a file URL or the plain path `dockutil` sometimes writes.
    private static func path(of tile: [String: Any]) -> String? {
        guard let data = tile["tile-data"] as? [String: Any],
              let file = data["file-data"] as? [String: Any],
              let s = file["_CFURLString"] as? String else { return nil }
        let p = s.hasPrefix("file://") ? (URL(string: s)?.path ?? s) : s
        return p.hasSuffix("/") && p.count > 1 ? String(p.dropLast()) : p
    }

    private static func fileData(_ url: URL) -> [String: Any] {
        ["_CFURLString": url.absoluteString, "_CFURLStringType": 15]
    }

    static func hasApps(_ urls: [URL]) -> Bool {
        let present = Set(tiles(apps).compactMap(path))
        return !urls.isEmpty && urls.allSatisfy { present.contains($0.path) }
    }

    static func hasFolder(_ url: URL) -> Bool {
        tiles(others).contains { path(of: $0) == url.path }
    }

    /// Pins the apps together on the left, after Claude's own tile when it's there.
    static func pin(_ urls: [URL]) {
        let wanted = Set(urls.map(\.path))
        var list = tiles(apps).filter { !wanted.contains(path(of: $0) ?? "") }
        let claude = list.lastIndex { (path(of: $0) ?? "").hasSuffix("/Claude.app") }
        let new = urls.map { url -> [String: Any] in
            ["tile-type": "file-tile", "tile-data": ["file-data": fileData(url)]]
        }
        list.insert(contentsOf: new, at: claude.map { $0 + 1 } ?? list.endIndex)
        set(apps, list)
        restart()
    }

    static func unpin(_ urls: [URL]) {
        let gone = Set(urls.map(\.path))
        set(apps, tiles(apps).filter { !gone.contains(path(of: $0) ?? "") })
        restart()
    }

    /// Adds the folder on the right as a stack sorted by name, like Downloads.
    static func addFolder(_ url: URL) {
        var list = tiles(others).filter { path(of: $0) != url.path }
        list.append([
            "tile-type": "directory-tile",
            "tile-data": [
                "file-data": fileData(url),
                "arrangement": 1, // by name
                "displayas": 0,   // stack
                "showas": 0,      // automatic
            ] as [String: Any],
        ])
        set(others, list)
        restart()
    }

    static func removeFolder(_ url: URL) {
        set(others, tiles(others).filter { path(of: $0) != url.path })
        restart()
    }

    /// Points tiles under `old` at the same paths under `new` (after the folder moved).
    static func repath(from old: URL, to new: URL) {
        var changed = false
        for key in [apps, others] {
            let list = tiles(key).map { tile -> [String: Any] in
                guard let p = path(of: tile), p == old.path || p.hasPrefix(old.path + "/") else { return tile }
                changed = true
                let moved = URL(fileURLWithPath: new.path + p.dropFirst(old.path.count))
                var tile = tile
                var data = tile["tile-data"] as? [String: Any] ?? [:]
                data["file-data"] = fileData(moved)
                tile["tile-data"] = data
                return tile
            }
            set(key, list)
        }
        if changed { restart() }
    }

    private static func restart() {
        CFPreferencesAppSynchronize(domain)
        Launcher.run("/usr/bin/killall", ["Dock"])
    }
}
