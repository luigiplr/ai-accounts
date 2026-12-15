import AppKit
import CoreServices

/// Writes the small launcher apps in ~/Applications/Claude Accounts.
///
/// Each launcher is a shell script in an app bundle, so it keeps working from the
/// Dock or Spotlight without this app running, and survives this app being deleted.
/// - Claude's signed build ignores CLAUDE_USER_DATA_DIR, but honours Electron's
///   `--user-data-dir`, which keeps the accounts apart.
/// - Claude doesn't stop a second copy on the same data folder, and two copies on one
///   folder can damage it, so a launcher brings a running copy forward instead.
/// - A running app's Dock tile shows its own bundle's icon. So each extra account runs
///   from an APFS clone of Claude.app (near-zero extra disk) carrying the badge as its
///   Finder icon; Claude's signed contents are never changed. The clone is remade when
///   Claude.app is newer, and the badge is put back if an update to the clone drops it.
enum Launcher {
    static let personalName = "Personal"

    /// Brings a running instance forward by pid. Needs no permissions.
    private static let activate = #"function run(a){ObjC.import("AppKit");$.NSRunningApplication.runningApplicationWithProcessIdentifier(+a[0]).activateWithOptions(3)}"#
    private static let setIcon = #"function run(a){ObjC.import("AppKit");$.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile(a[0]),a[1],0)}"#

    static func personalScript(claude: URL) -> String {
        """
        #!/bin/bash
        # Made by Accounts for Claude Desktop. Opens Claude on its default data folder.
        pid=$(/bin/ps -axo pid=,command= | /usr/bin/grep -E '/Contents/MacOS/Claude( |$)' | /usr/bin/grep -v -e '--user-data-dir' -e grep | /usr/bin/awk '{print $1; exit}')
        [ -n "$pid" ] && exec /usr/bin/osascript -l JavaScript -e '\(activate)' "$pid"
        exec /usr/bin/open -n -a \(shellQuote(claude.path))

        """
    }

    static func accountScript(name: String, claude: URL) -> String {
        """
        #!/bin/bash
        # Made by Accounts for Claude Desktop. Opens Claude for the \(name) account,
        # from a clone of Claude.app that carries this account's badge icon.
        data=\(shellQuote(Paths.data(named: name).path))
        src=\(shellQuote(claude.path))
        dst=\(shellQuote(Paths.clone(named: name).path))
        icon="$(cd "$(dirname "$0")/../Resources" && pwd)/AppIcon.icns"
        pid=$(/usr/bin/pgrep -f -- "/Contents/MacOS/Claude --user-data-dir=$data\\$" | /usr/bin/head -1)
        [ -n "$pid" ] && exec /usr/bin/osascript -l JavaScript -e '\(activate)' "$pid"
        ver() { /usr/bin/defaults read "$1/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null; }
        s=$(ver "$src"); d=$(ver "$dst")
        if [ -z "$d" ] || [ "$(printf '%s\\n%s\\n' "$s" "$d" | /usr/bin/sort -V | /usr/bin/tail -1)" != "$d" ]; then
          /bin/mkdir -p "$(dirname "$dst")" && /bin/rm -rf "$dst" && /bin/cp -cR "$src" "$dst"
        fi
        if [ ! -e "$dst/Icon"$'\\r' ]; then
          /usr/bin/osascript -l JavaScript -e '\(setIcon)' "$icon" "$dst" >/dev/null
        fi
        exec /usr/bin/open -n -a "$dst" --args --user-data-dir="$data"

        """
    }

    /// True when the launcher's script or Info.plist isn't the one this version writes.
    static func isStale(name: String) -> Bool {
        guard let claude = Paths.claudeApp else { return false }
        let contents = Paths.launcher(named: name).appending(path: "Contents")
        let expected = name == personalName ? personalScript(claude: claude) : accountScript(name: name, claude: claude)
        let script = try? String(contentsOf: contents.appending(path: "MacOS/launch"), encoding: .utf8)
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))
        return script != expected || info?["ClaudeAccountName"] as? String != name
    }

    /// Creates or refreshes a launcher. `logo` nil keeps the one already saved.
    static func write(name: String, logo: NSImage?) throws {
        guard let claude = Paths.claudeApp else { throw LauncherError.noClaude }
        let fm = FileManager.default
        let app = Paths.launcher(named: name)
        let contents = app.appending(path: "Contents")
        let macOS = contents.appending(path: "MacOS"), resources = contents.appending(path: "Resources")
        try fm.createDirectory(at: macOS, withIntermediateDirectories: true)
        try fm.createDirectory(at: resources, withIntermediateDirectories: true)

        let isPersonal = name == personalName
        let logoURL = resources.appending(path: "Logo.png")
        let iconURL = resources.appending(path: "AppIcon.icns")
        if let logo { try BadgeIcon.writePNG(logo, to: logoURL) }
        let savedLogo = isPersonal ? nil : NSImage(contentsOf: logoURL)
        // A launcher made by hand before this app has an icon but no Logo.png: keep it.
        if isPersonal || savedLogo != nil || !fm.fileExists(atPath: iconURL.path) {
            guard let icon = BadgeIcon.render(logo: savedLogo) else { throw LauncherError.icon }
            try BadgeIcon.writeICNS(icon, to: iconURL)
        }

        let id = Paths.launcherIDPrefix + (isPersonal ? "personal" : slug(name))
        let info: [String: Any] = [
            "CFBundleName": "Claude \(name)",
            "CFBundleDisplayName": "Claude \(name)",
            "CFBundleIdentifier": id,
            "CFBundleExecutable": "launch",
            "CFBundleIconFile": "AppIcon",
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            "ClaudeAccountName": name,
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))

        let script = macOS.appending(path: "launch")
        let body = isPersonal ? personalScript(claude: claude) : accountScript(name: name, claude: claude)
        try body.write(to: script, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        // Ad-hoc sign so the bundle is well-formed, then tell Launch Services and the
        // Dock that its icon changed.
        _ = run("/usr/bin/codesign", ["--force", "-s", "-", app.path])
        LSRegisterURL(app as CFURL, true)
        NSWorkspace.shared.noteFileSystemChanged(app.path)

        // A clone already made gets the new badge now rather than on next launch.
        let clone = Paths.clone(named: name)
        if !isPersonal, fm.fileExists(atPath: clone.path) {
            NSWorkspace.shared.setIcon(NSImage(contentsOf: iconURL), forFile: clone.path)
        }
    }

    static func remove(name: String, deleteData: Bool) throws {
        let fm = FileManager.default
        for url in [Paths.launcher(named: name), Paths.clone(named: name)] where fm.fileExists(atPath: url.path) {
            LSRegisterURL(url as CFURL, false)
            try fm.removeItem(at: url)
        }
        if deleteData, name != personalName {
            let data = Paths.data(named: name)
            if fm.fileExists(atPath: data.path) { try fm.trashItem(at: data, resultingItemURL: nil) }
        }
    }

    static func slug(_ name: String) -> String {
        let s = name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }
        return s.isEmpty ? "account" : String(String.UnicodeScalarView(s))
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    @discardableResult
    static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}

enum LauncherError: LocalizedError {
    case noClaude, icon
    var errorDescription: String? {
        switch self {
        case .noClaude: "Claude Desktop isn't installed."
        case .icon: "Couldn't make the icon."
        }
    }
}
