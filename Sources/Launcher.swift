import AppKit
import CoreServices

/// Writes the small launcher apps in ~/Applications/AI Accounts/<provider>.
///
/// Each launcher is a shell script in an app bundle, so it keeps working from the
/// Dock or Spotlight without this app running, and survives this app being deleted.
/// What keeps accounts apart comes from the provider (`Separation`): a flag that
/// points the app at the account's own data folder, and any environment.
/// - The apps don't stop a second copy on the same data folder, and two copies on one
///   folder can damage it, so a launcher brings a running copy forward instead.
/// - A running app's Dock tile shows its own bundle's icon. So each extra account runs
///   from an APFS clone of the app (near-zero extra disk) carrying the badge as its
///   Finder icon; the app's signed contents are never changed. This app makes the clone,
///   remakes it when the app is newer, and puts the badge back if an update drops it.
enum Launcher {
    static let personalName = "Personal"
    /// Bumped when the icon's drawing changes, so launchers get redrawn.
    /// 2: the badge stays inside the icon's rounded square (macOS 26 plates icons that don't).
    static let iconVersion = 2

    /// Brings a running instance forward by pid. Needs no permissions.
    private static let activate = #"function run(a){ObjC.import("AppKit");$.NSRunningApplication.runningApplicationWithProcessIdentifier(+a[0]).activateWithOptions(3)}"#

    /// This app's own link scheme: a launcher hands an account over with
    /// ai-accounts://open?provider=<id>&account=<name> when its copy needs preparing.
    static let scheme = "ai-accounts"

    /// Takes the provider's links back a few seconds after its app starts (Router),
    /// in the background so the launcher can exit. Only while the provider has more
    /// than one account; with one, its links go to its app as usual.
    private static func reclaim(_ provider: Provider) -> String {
        provider.linkSchemes.isEmpty || !Router.routes(provider) ? ""
            : "( /bin/sleep 6; /usr/bin/osascript -l JavaScript -e '\(Router.reclaimScript(provider))' ) >/dev/null 2>&1 &\n"
    }

    /// `open`'s options for an account's environment and arguments.
    private static func openOptions(_ separation: Separation, data: String) -> String {
        let env = separation.environment(URL(fileURLWithPath: data)).sorted { $0.key < $1.key }
            .map { "--env \(shellQuote("\($0.key)=\($0.value)")) " }.joined()
        return "\(env)--args \(separation.flag)=\"$data\""
    }

    // The scripts never change an app bundle. macOS asks for App Management on
    // behalf of whatever does, and for a script that would be "bash". Copying
    // the app and badging the copy happen in this app instead (prepareClone).

    static func personalScript(_ provider: Provider, app: URL, separation: Separation) -> String {
        """
        #!/bin/bash
        # Made by AI Accounts. Opens \(provider.name) on its default data folder.
        pid=$(/bin/ps -axo pid=,command= | /usr/bin/grep -E '/Contents/MacOS/\(provider.executable)( |$)' | /usr/bin/grep -v -e '\(separation.flag)' -e grep | /usr/bin/awk '{print $1; exit}')
        [ -n "$pid" ] && exec /usr/bin/osascript -l JavaScript -e '\(activate)' "$pid"
        \(reclaim(provider))exec /usr/bin/open -n -a \(shellQuote(app.path))

        """
    }

    static func accountScript(name: String, provider: Provider, app: URL, separation: Separation) -> String {
        let query = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name
        let data = provider.data(for: name)?.path ?? ""
        // Folders the app needs before it starts (Separation.folders), made here too so
        // a launcher works without this app.
        let folders = separation.folders.isEmpty ? ""
            : "\n/bin/mkdir -p -m 700 \"$data\" " + separation.folders.map { "\"$data\"/\(shellQuote($0))" }.joined(separator: " ")
        let find = """
            pid=$(/usr/bin/pgrep -f -- "/Contents/MacOS/\(provider.executable) \(separation.flag)=$data\\$" | /usr/bin/head -1)
            [ -n "$pid" ] && exec /usr/bin/osascript -l JavaScript -e '\(activate)' "$pid"
            """ + folders
        guard separation.ownCopy else {
            return """
            #!/bin/bash
            # Made by AI Accounts. Opens \(provider.name) for the \(name) account.
            data=\(shellQuote(data))
            \(find)
            \(reclaim(provider))exec /usr/bin/open -n -a \(shellQuote(app.path)) \(openOptions(separation, data: data))

            """
        }
        return """
        #!/bin/bash
        # Made by AI Accounts. Opens \(provider.name) for the \(name) account,
        # from its own copy of \(app.lastPathComponent), which carries this account's badge.
        data=\(shellQuote(data))
        src=\(shellQuote(app.path))
        dst=\(shellQuote(Paths.clone(named: name, provider: provider).path))
        \(find)
        \(reclaim(provider))ver() { /usr/bin/defaults read "$1/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null; }
        s=$(ver "$src"); d=$(ver "$dst")
        if [ -n "$d" ] && [ -e "$dst/Icon"$'\\r' ] && [ "$(printf '%s\\n%s\\n' "$s" "$d" | /usr/bin/sort -V | /usr/bin/tail -1)" = "$d" ]; then
          exec /usr/bin/open -n -a "$dst" \(openOptions(separation, data: data))
        fi
        # The copy is missing, out of date or lost its badge: the app prepares it.
        /usr/bin/open "\(scheme)://open?provider=\(provider.id)&account=\(query)" 2>/dev/null && exit 0
        # Without the app, open the account from \(provider.name) itself, unbadged.
        exec /usr/bin/open -n -a "$src" \(openOptions(separation, data: data))

        """
    }

    private static func script(name: String, provider: Provider) throws -> String {
        guard let separation = provider.separation else { throw LauncherError.unavailable(provider) }
        guard let app = provider.app else { throw LauncherError.notInstalled(provider) }
        return name == personalName
            ? personalScript(provider, app: app, separation: separation)
            : accountScript(name: name, provider: provider, app: app, separation: separation)
    }

    /// Makes sure the account's copy of its app exists, is current and wears its
    /// badge. Copying clones on APFS, so it's quick and takes no real space.
    static func prepareClone(name: String, provider: Provider) async throws -> URL {
        guard let source = provider.app else { throw LauncherError.notInstalled(provider) }
        let clone = Paths.clone(named: name, provider: provider)
        let fm = FileManager.default
        func version(_ app: URL) -> String? {
            NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
        }
        let src = version(source), dst = version(clone)
        let stale = dst == nil || (src.map { dst!.compare($0, options: .numeric) == .orderedAscending } ?? false)
        if stale {
            try await Task.detached(priority: .userInitiated) {
                try fm.createDirectory(at: Paths.instances, withIntermediateDirectories: true)
                if fm.fileExists(atPath: clone.path) { try fm.removeItem(at: clone) }
                try fm.copyItem(at: source, to: clone)
            }.value
        }
        if !fm.fileExists(atPath: clone.appending(path: "Icon\r").path) {
            let icns = Paths.launcher(named: name, provider: provider).appending(path: "Contents/Resources/AppIcon.icns")
            NSWorkspace.shared.setIcon(NSImage(contentsOf: icns), forFile: clone.path)
        }
        return clone
    }

    /// True when the launcher's script or Info.plist isn't the one this version writes.
    static func isStale(name: String, provider: Provider) -> Bool {
        guard let expected = try? script(name: name, provider: provider) else { return false }
        let contents = Paths.launcher(named: name, provider: provider).appending(path: "Contents")
        let script = try? String(contentsOf: contents.appending(path: "MacOS/launch"), encoding: .utf8)
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))
        return script != expected || info?["ClaudeAccountName"] as? String != name
            || (info?["ClaudeAccountsIconVersion"] as? Int ?? 0) < iconVersion
    }

    /// Creates or refreshes a launcher. `logo` nil keeps the one already saved.
    static func write(name: String, provider: Provider, logo: NSImage?) throws {
        let body = try script(name: name, provider: provider)
        let fm = FileManager.default
        let app = Paths.launcher(named: name, provider: provider)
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
        let drawnWith = (NSDictionary(contentsOf: contents.appending(path: "Info.plist"))?["ClaudeAccountsIconVersion"] as? Int) ?? 0
        if isPersonal || logo != nil || (savedLogo != nil && drawnWith < iconVersion) || !fm.fileExists(atPath: iconURL.path) {
            guard let icon = BadgeIcon.render(logo: savedLogo, provider: provider) else { throw LauncherError.icon }
            try BadgeIcon.writeICNS(icon, to: iconURL)
        }

        let id = provider.launcherIDPrefix + (isPersonal ? "personal" : slug(name))
        let info: [String: Any] = [
            "CFBundleName": "\(provider.name) \(name)",
            "CFBundleDisplayName": "\(provider.name) \(name)",
            "CFBundleIdentifier": id,
            "CFBundleExecutable": "launch",
            "CFBundleIconFile": "AppIcon",
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            "ClaudeAccountName": name,
            "ClaudeAccountsIconVersion": iconVersion,
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))

        let launch = macOS.appending(path: "launch")
        try body.write(to: launch, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launch.path)

        // Ad-hoc sign so the bundle is well-formed, then tell Launch Services and the
        // Dock that its icon changed.
        _ = run("/usr/bin/codesign", ["--force", "-s", "-", app.path])
        LSRegisterURL(app as CFURL, true)
        NSWorkspace.shared.noteFileSystemChanged(app.path)

        // A clone already made gets the new badge now rather than on next launch.
        let clone = Paths.clone(named: name, provider: provider)
        if !isPersonal, fm.fileExists(atPath: clone.path) {
            NSWorkspace.shared.setIcon(NSImage(contentsOf: iconURL), forFile: clone.path)
        }
    }

    static func remove(name: String, provider: Provider, deleteData: Bool) throws {
        let fm = FileManager.default
        for url in [Paths.launcher(named: name, provider: provider), Paths.clone(named: name, provider: provider)]
        where fm.fileExists(atPath: url.path) {
            LSRegisterURL(url as CFURL, false)
            try fm.removeItem(at: url)
        }
        if deleteData, name != personalName, let data = provider.data(for: name), fm.fileExists(atPath: data.path) {
            try fm.trashItem(at: data, resultingItemURL: nil)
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
    case notInstalled(Provider), unavailable(Provider), icon
    var errorDescription: String? {
        switch self {
        case .notInstalled(let p): "\(p.name) isn't installed."
        case .unavailable(let p): p.unavailableReason
        case .icon: "Couldn't make the icon."
        }
    }
}
