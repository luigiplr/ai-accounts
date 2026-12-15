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

    /// The Dock's preferences belong to the Mac's user, not the home folder, so a
    /// demo in a throwaway home (scripts/screenshots.sh) reads them but never writes.
    private static func set(_ key: String, _ value: [[String: Any]]) {
        guard !Paths.isThrowawayHome else { return }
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

    /// Removes tiles of ours that point nowhere: the old "Claude Accounts" stack after
    /// its folder moved, launchers that were renamed or removed, and anything a test
    /// run left pointing into a temporary folder. Tiles of other apps are left alone.
    static func pruneMissing() {
        let fm = FileManager.default
        func ours(_ p: String) -> Bool {
            p.contains("/Applications/Claude Accounts") || p.contains("/Applications/AI Accounts")
        }
        var changed = false
        for key in [apps, others] {
            let all = tiles(key)
            let kept = all.filter { tile in
                guard let p = path(of: tile), ours(p) else { return true }
                return fm.fileExists(atPath: p) && !p.hasPrefix("/private/var/folders/") && !p.hasPrefix("/var/folders/")
            }
            if kept.count != all.count { set(key, kept); changed = true }
        }
        if changed { restart() }
    }

    static func hasFolder(_ url: URL) -> Bool {
        tiles(others).contains { path(of: $0) == url.path }
    }

    /// Pins the apps together on the left, after the providers' own apps when
    /// they're there.
    static func pin(_ urls: [URL]) {
        let wanted = Set(urls.map(\.path))
        var list = tiles(apps).filter { !wanted.contains(path(of: $0) ?? "") }
        let own = Set(Provider.all.compactMap { $0.app?.path })
        let anchor = list.lastIndex { own.contains(path(of: $0) ?? "") }
        let new = urls.map { url -> [String: Any] in
            ["tile-type": "file-tile", "tile-data": ["file-data": fileData(url)]]
        }
        list.insert(contentsOf: new, at: anchor.map { $0 + 1 } ?? list.endIndex)
        set(apps, list)
        restart()
    }

    static func unpin(_ urls: [URL]) {
        let gone = Set(urls.map(\.path))
        set(apps, tiles(apps).filter { !gone.contains(path(of: $0) ?? "") })
        restart()
    }

    /// Adds each folder that isn't there yet on the right, as a stack sorted by
    /// name, like Downloads.
    /// One entry by Downloads per app: a stack of its folder when it has more than one
    /// account, or just that account's launcher when it has one, since a stack of a
    /// single item is only a detour. Moves an app from one form to the other as its
    /// accounts change. Changes nothing (and doesn't restart the Dock) when all is in place.
    static func placeStacks(_ groups: [(folder: URL, launchers: [URL])]) {
        let all = tiles(others)
        var list = all
        for group in groups {
            let mine = Set([group.folder.path] + group.launchers.map(\.path))
            let want = group.launchers.count == 1 ? group.launchers[0] : group.folder
            let at = list.firstIndex { mine.contains(path(of: $0) ?? "") }
            list.removeAll { mine.contains(path(of: $0) ?? "") }
            let tile: [String: Any] = group.launchers.count == 1
                ? ["tile-type": "file-tile", "tile-data": ["file-data": fileData(want)]]
                : ["tile-type": "directory-tile",
                   "tile-data": ["file-data": fileData(want), "arrangement": 1, "displayas": 0, "showas": 0] as [String: Any]]
            list.insert(tile, at: min(at ?? list.endIndex, list.endIndex))
        }
        guard list.map(path) != all.map(path) || zip(list, all).contains(where: { ($0["tile-type"] as? String) != ($1["tile-type"] as? String) }) else { return }
        set(others, list)
        restart()
    }

    /// Takes the apps' entries by Downloads away, in either form.
    static func removeStacks(_ groups: [(folder: URL, launchers: [URL])]) {
        let gone = Set(groups.flatMap { [$0.folder.path] + $0.launchers.map(\.path) })
        let list = tiles(others)
        let kept = list.filter { !gone.contains(path(of: $0) ?? "") }
        guard kept.count != list.count else { return }
        set(others, kept)
        restart()
    }

    /// True when any tile by Downloads points at one of `paths`.
    static func anyOthers(at paths: Set<String>) -> Bool {
        tiles(others).contains { paths.contains(path(of: $0) ?? "") }
    }

    /// True when every app has its entry by Downloads, as a stack or a single launcher.
    static func hasStacks(_ groups: [(folder: URL, launchers: [URL])]) -> Bool {
        let present = Set(tiles(others).compactMap(path))
        return !groups.isEmpty && groups.allSatisfy { g in
            present.contains((g.launchers.count == 1 ? g.launchers[0] : g.folder).path)
        }
    }

    static func addFolders(_ urls: [URL]) {
        var list = tiles(others)
        let present = Set(list.compactMap(path))
        let missing = urls.filter { !present.contains($0.path) }
        guard !missing.isEmpty else { return }
        for url in missing {
            list.append([
                "tile-type": "directory-tile",
                "tile-data": [
                    "file-data": fileData(url),
                    "arrangement": 1, // by name
                    "displayas": 0,   // stack
                    "showas": 0,      // automatic
                ] as [String: Any],
            ])
        }
        set(others, list)
        restart()
    }

    static func removeFolders(_ urls: [URL]) {
        let gone = Set(urls.map(\.path))
        let list = tiles(others)
        let kept = list.filter { !gone.contains(path(of: $0) ?? "") }
        guard kept.count != list.count else { return }
        set(others, kept)
        restart()
    }

    /// Points tiles under `old` at the same paths under `new` (after the folder moved).
    static func repath(from old: URL, to new: URL) {
        rewrite { p in
            p == old.path || p.hasPrefix(old.path + "/") ? new.path + p.dropFirst(old.path.count) : nil
        }
    }

    /// Points tiles at exactly these paths at where they moved.
    static func repath(_ moves: [(from: URL, to: URL)]) {
        guard !moves.isEmpty else { return }
        let map = Dictionary(moves.map { ($0.from.path, $0.to.path) }, uniquingKeysWith: { first, _ in first })
        rewrite { map[$0] }
    }

    /// Gives each tile that `newPath` maps its new path. Writes and restarts the
    /// Dock only when something changed.
    private static func rewrite(_ newPath: (String) -> String?) {
        var changed = false
        for key in [apps, others] {
            var touched = false
            let list = tiles(key).map { tile -> [String: Any] in
                guard let p = path(of: tile), let moved = newPath(p) else { return tile }
                touched = true
                var tile = tile
                var data = tile["tile-data"] as? [String: Any] ?? [:]
                data["file-data"] = fileData(URL(fileURLWithPath: moved))
                tile["tile-data"] = data
                return tile
            }
            if touched { set(key, list); changed = true }
        }
        if changed { restart() }
    }

    private static func restart() {
        guard !Paths.isThrowawayHome else { return }
        CFPreferencesAppSynchronize(domain)
        Launcher.run("/usr/bin/killall", ["Dock"])
    }
}
