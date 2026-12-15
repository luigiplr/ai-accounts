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
///
/// An account has a key and a title. The key is the name it was added under
/// ("Personal" for the first account) and never changes: it picks the data folder
/// and the copy of the app, so renaming never moves data or loses the sign-in. The
/// title is what people see, and names the launcher's file, so the Dock, Finder and
/// Spotlight show it. Both live in the launcher's Info.plist, which is how a
/// launcher is found again after a rename (`url(for:provider:)`).
enum Launcher {
    static let personalName = "Personal"
    /// Info.plist keys for an account's key (named before the app had other
    /// providers) and its title. A launcher without a title shows its key.
    static let keyKey = "ClaudeAccountName", titleKey = "AIAccountsTitle"
    /// The website its logo came from, when one was given, for the edit sheet.
    static let websiteKey = "AIAccountsWebsite"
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

    /// The first account's launcher. It runs on the app's usual data folder, so it
    /// passes no flag. With a logo, it runs from its own copy of the app, like the
    /// other accounts, so its Dock tile wears the badge.
    // Only apps started by launchd (parent pid 1) count: an extra account's helpers,
    // like Cursor's extension host, also run the app's executable without the
    // data-folder flag, and would look like the first account being open.
    static func personalScript(_ provider: Provider, app: URL, separation: Separation, badged: Bool = false) -> String {
        // Matches the app or a copy of it, started without the data-folder flag.
        let find = """
            pid=$(/bin/ps -axo pid=,ppid=,command= | /usr/bin/awk '$2 == 1' | /usr/bin/grep -E '/Contents/MacOS/\(provider.executable)( |$)' | /usr/bin/grep -v -e '\(separation.flag)' -e grep | /usr/bin/awk '{print $1; exit}')
            [ -n "$pid" ] && exec /usr/bin/osascript -l JavaScript -e '\(activate)' "$pid"
            """
        guard badged else {
            return """
            #!/bin/bash
            # Made by AI Accounts. Opens \(provider.name) on its default data folder.
            \(find)
            \(reclaim(provider))exec /usr/bin/open -n -a \(shellQuote(app.path))

            """
        }
        return """
        #!/bin/bash
        # Made by AI Accounts. Opens \(provider.name) on its default data folder, from its
        # own copy of \(app.lastPathComponent), which carries this account's badge.
        src=\(shellQuote(app.path))
        dst=\(shellQuote(Paths.clone(named: personalName, provider: provider).path))
        \(find)
        \(reclaim(provider))\(fromCopy(provider, name: personalName, options: ""))
        """
    }

    /// The end of a launcher that runs its account from its own copy of the app
    /// (`$src`, copied to `$dst`), with `options` after `open`'s arguments.
    private static func fromCopy(_ provider: Provider, name: String, options: String) -> String {
        let query = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name
        return """
        ver() { /usr/bin/defaults read "$1/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null; }
        s=$(ver "$src"); d=$(ver "$dst")
        if [ -n "$d" ] && [ -e "$dst/Icon"$'\\r' ] && [ "$(printf '%s\\n%s\\n' "$s" "$d" | /usr/bin/sort -V | /usr/bin/tail -1)" = "$d" ]; then
          exec /usr/bin/open -n -a "$dst"\(options)
        fi
        # The copy is missing, out of date or lost its badge: the app prepares it.
        /usr/bin/open "\(scheme)://open?provider=\(provider.id)&account=\(query)" 2>/dev/null && exit 0
        # Without the app, open the account from \(provider.name) itself, unbadged.
        exec /usr/bin/open -n -a "$src"\(options)

        """
    }

    static func accountScript(name: String, provider: Provider, app: URL, separation: Separation) -> String {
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
        \(reclaim(provider))\(fromCopy(provider, name: name, options: " " + openOptions(separation, data: data)))
        """
    }

    private static func script(name: String, provider: Provider) throws -> String {
        guard let separation = provider.separation else { throw LauncherError.unavailable(provider) }
        guard let app = provider.app else { throw LauncherError.notInstalled(provider) }
        return name == personalName
            ? personalScript(provider, app: app, separation: separation, badged: runsFromCopy(name, provider: provider))
            : accountScript(name: name, provider: provider, app: app, separation: separation)
    }

    /// The account's saved logo, if it has one.
    static func logo(of launcher: URL) -> URL? {
        let url = launcher.appending(path: "Contents/Resources/Logo.png")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Whether the account runs from its own badged copy of the app: always for the
    /// other accounts of a provider that copies, and for the first account only once
    /// it has a logo (without one, the app's own icon is the right one).
    static func runsFromCopy(_ key: String, provider: Provider) -> Bool {
        guard provider.separation?.ownCopy == true else { return false }
        return key != personalName || logo(of: url(for: key, provider: provider)) != nil
    }

    /// The account a launcher opens, from its Info.plist, or from its file name for
    /// one made by hand.
    static func key(of launcher: URL, provider: Provider) -> String {
        NSDictionary(contentsOf: launcher.appending(path: "Contents/Info.plist"))?[keyKey] as? String
            ?? launcher.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "\(provider.name) ", with: "")
    }

    /// The launcher of the account with this key, wherever its title put it.
    static func locate(_ key: String, provider: Provider) -> URL? {
        let urls = (try? FileManager.default.contentsOfDirectory(at: Paths.folder(provider), includingPropertiesForKeys: nil)) ?? []
        return urls.first { $0.pathExtension == "app" && self.key(of: $0, provider: provider) == key }
    }

    /// Where the account's launcher is, or goes when it's new: under its key.
    static func url(for key: String, provider: Provider) -> URL {
        locate(key, provider: provider) ?? Paths.launcher(named: key, provider: provider)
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
            let icns = url(for: name, provider: provider).appending(path: "Contents/Resources/AppIcon.icns")
            NSWorkspace.shared.setIcon(NSImage(contentsOf: icns), forFile: clone.path)
        }
        return clone
    }

    /// True when the launcher's script or Info.plist isn't the one this version writes.
    static func isStale(name: String, provider: Provider) -> Bool {
        guard let expected = try? script(name: name, provider: provider) else { return false }
        let contents = url(for: name, provider: provider).appending(path: "Contents")
        let script = try? String(contentsOf: contents.appending(path: "MacOS/launch"), encoding: .utf8)
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))
        return script != expected || info?[keyKey] as? String != name
            || (info?["ClaudeAccountsIconVersion"] as? Int ?? 0) < iconVersion
    }

    /// Creates or refreshes the launcher of the account with key `name`. `logo` nil
    /// keeps the one already saved, unless `clearLogo`; `title` and `website` nil keep
    /// theirs.
    static func write(name: String, provider: Provider, logo: NSImage?, clearLogo: Bool = false,
                      title: String? = nil, website: String? = nil) throws {
        _ = try script(name: name, provider: provider) // the app is there and can have accounts
        let fm = FileManager.default
        let found = locate(name, provider: provider)
        let app = found ?? Paths.launcher(named: name, provider: provider)
        // A new account's file can only be taken by another account renamed to its name.
        if found == nil, fm.fileExists(atPath: app.path) { throw LauncherError.taken(name) }
        let contents = app.appending(path: "Contents")
        let macOS = contents.appending(path: "MacOS"), resources = contents.appending(path: "Resources")
        try fm.createDirectory(at: macOS, withIntermediateDirectories: true)
        try fm.createDirectory(at: resources, withIntermediateDirectories: true)

        let isPersonal = name == personalName
        let logoURL = resources.appending(path: "Logo.png")
        let iconURL = resources.appending(path: "AppIcon.icns")
        if let logo { try BadgeIcon.writePNG(logo, to: logoURL) }
        else if clearLogo, fm.fileExists(atPath: logoURL.path) { try fm.removeItem(at: logoURL) }
        let savedLogo = NSImage(contentsOf: logoURL)
        // A launcher made by hand before this app has an icon but no Logo.png: keep it.
        let old = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))
        let drawnWith = old?["ClaudeAccountsIconVersion"] as? Int ?? 0
        let title = title ?? old?[titleKey] as? String ?? name
        let website = website ?? old?[websiteKey] as? String ?? ""
        if isPersonal || logo != nil || clearLogo || (savedLogo != nil && drawnWith < iconVersion) || !fm.fileExists(atPath: iconURL.path) {
            guard let icon = BadgeIcon.render(logo: savedLogo, provider: provider) else { throw LauncherError.icon }
            try BadgeIcon.writeICNS(icon, to: iconURL)
        }

        let id = provider.launcherIDPrefix + (isPersonal ? "personal" : slug(name))
        var info: [String: Any] = [
            "CFBundleName": "\(provider.name) \(title)",
            "CFBundleDisplayName": "\(provider.name) \(title)",
            "CFBundleIdentifier": id,
            "CFBundleExecutable": "launch",
            "CFBundleIconFile": "AppIcon",
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            keyKey: name,
            titleKey: title,
            "ClaudeAccountsIconVersion": iconVersion,
        ]
        if !website.isEmpty { info[websiteKey] = website }
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))

        // After the logo, which decides whether the first account runs from a copy.
        let body = try script(name: name, provider: provider)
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
        if fm.fileExists(atPath: clone.path) {
            NSWorkspace.shared.setIcon(NSImage(contentsOf: iconURL), forFile: clone.path)
        }
    }

    /// Renames an account's launcher file for a new title; `write` with the title
    /// then puts it in its Info.plist. The key, data folder and copy of the app stay,
    /// and a running account keeps running. Returns the move, for the Dock.
    static func move(name: String, provider: Provider, to title: String) throws -> (from: URL, to: URL)? {
        let fm = FileManager.default
        let old = url(for: name, provider: provider)
        // Beside the old one: both are in the provider's folder, but this keeps the
        // path spelt the same way, which comparing and the Dock's tiles need.
        let new = old.deletingLastPathComponent()
            .appending(path: Paths.launcher(named: title, provider: provider).lastPathComponent, directoryHint: .isDirectory)
        var move: (from: URL, to: URL)?
        if old.lastPathComponent != new.lastPathComponent {
            // The volume is usually case-insensitive, so after a change of case alone
            // the new name is already there: it's this same file.
            let caseOnly = old.lastPathComponent.caseInsensitiveCompare(new.lastPathComponent) == .orderedSame
            if fm.fileExists(atPath: new.path), !caseOnly { throw LauncherError.taken(title) }
            LSRegisterURL(old as CFURL, false)
            if caseOnly {
                let step = old.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).app", directoryHint: .isDirectory)
                try fm.moveItem(at: old, to: step)
                try fm.moveItem(at: step, to: new)
            } else {
                try fm.moveItem(at: old, to: new)
            }
            move = (old, new)
        }
        return move
    }

    static func remove(name: String, provider: Provider, deleteData: Bool) throws {
        let fm = FileManager.default
        for item in [url(for: name, provider: provider), Paths.clone(named: name, provider: provider)]
        where fm.fileExists(atPath: item.path) {
            LSRegisterURL(item as CFURL, false)
            try fm.removeItem(at: item)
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
    case notInstalled(Provider), unavailable(Provider), icon, taken(String)
    var errorDescription: String? {
        switch self {
        case .notInstalled(let p): "\(p.name) isn't installed."
        case .unavailable(let p): p.unavailableReason
        case .icon: "Couldn't make the icon."
        case .taken(let name): "Another launcher is already called \(name)."
        }
    }
}
