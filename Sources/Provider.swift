import AppKit

/// An AI app whose accounts can live side by side: its app, its links, how its
/// accounts are kept apart, and its own folder of launchers.
///
/// Each provider is one file (ProviderClaude.swift, ProviderChatGPT.swift) that
/// declares a `static let` in an extension, plus a line in `all` below. Nothing
/// else in the app knows one provider from another.
struct Provider: Identifiable, Hashable {
    /// Short and stable: it names the provider in launcher bundle IDs.
    let id: String
    /// As people know it, and as its app is named in /Applications.
    let name: String
    let bundleID: String
    /// Link schemes its sign-ins come back on, which the router passes to the
    /// right account.
    var linkSchemes: [String] = []
    /// Where to get the app, for when it isn't installed.
    var download: URL?
    let accounts: Accounts

    /// How a provider's accounts are kept apart, or why they can't be.
    enum Accounts {
        case separate(Separation)
        /// One short line, shown wherever the provider is offered.
        case unavailable(reason: String)
    }

    /// Every provider, in the order they're shown and stacked in the Dock.
    static let all: [Provider] = [.claude, .chatgpt]

    static func == (a: Provider, b: Provider) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    static func with(bundleID: String?) -> Provider? { all.first { $0.bundleID == bundleID } }
    static func handling(scheme: String?) -> Provider? { all.first { $0.linkSchemes.contains(scheme ?? "") } }

    var separation: Separation? {
        if case .separate(let s) = accounts { s } else { nil }
    }

    var unavailableReason: String? {
        if case .unavailable(let reason) = accounts { reason } else { nil }
    }

    var isAvailable: Bool { separation != nil }

    /// The app itself, wherever Launch Services knows it from (usually /Applications),
    /// never one of this app's own copies.
    var app: URL? {
        let standard = URL(fileURLWithPath: "/Applications/\(name).app")
        if FileManager.default.fileExists(atPath: standard.path) { return standard }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .flatMap { $0.path.hasPrefix(Paths.launchers.path + "/") ? nil : $0 }
    }

    var isInstalled: Bool { app != nil }

    /// The name of the app's executable, as it shows in a process list.
    var executable: String {
        app.flatMap { NSDictionary(contentsOf: $0.appending(path: "Contents/Info.plist"))?["CFBundleExecutable"] as? String } ?? name
    }

    /// The installed app's own icon. None of the app's artwork ships with this one,
    /// so without the app it's a plain tile with the first letter.
    var icon: NSImage {
        if let app { return NSWorkspace.shared.icon(forFile: app.path) }
        return NSImage(size: NSSize(width: 512, height: 512), flipped: false) { [name] _ in
            let body = NSRect(x: 50, y: 50, width: 412, height: 412)
            NSColor(white: 0.32, alpha: 1).setFill()
            NSBezierPath(roundedRect: body, xRadius: 94, yRadius: 94).fill()
            let letter = String(name.prefix(1)) as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 220, weight: .semibold),
                .foregroundColor: NSColor(white: 1, alpha: 0.85),
            ]
            let size = letter.size(withAttributes: attrs)
            letter.draw(at: NSPoint(x: body.midX - size.width / 2, y: body.midY - size.height / 2), withAttributes: attrs)
            return true
        }
    }

    /// Bundle IDs of its launchers start with this.
    var launcherIDPrefix: String { "local.\(id)-launcher." }

    /// The data folder an account uses: the app's usual one for Personal, and one
    /// beside it, "<usual>-<name>", for each other account.
    func data(for account: String) -> URL? {
        guard let separation else { return nil }
        let usual = Paths.home.appending(path: separation.dataFolder, directoryHint: .isDirectory)
        return account == Launcher.personalName ? usual : usual.deletingLastPathComponent()
            .appending(path: "\(usual.lastPathComponent)-\(account)", directoryHint: .isDirectory)
    }
}

/// How one provider's accounts are kept apart on one Mac.
struct Separation {
    /// The app's usual data folder, under the home folder. Personal uses it.
    let dataFolder: String
    /// The command-line flag that points the app at another data folder, given
    /// as `<flag>=<folder>`.
    let flag: String
    /// Extra environment for an account's copy, when the app needs any.
    var environment: (URL) -> [String: String] = { _ in [:] }
    /// Whether each account runs from its own copy of the app (an APFS clone),
    /// which carries the badge, so the Dock shows it while the account is open.
    var ownCopy = true

    func arguments(_ data: URL) -> [String] { ["\(flag)=\(data.path)"] }

    /// The data folder a running copy was given, from its arguments; nil when it
    /// runs on the usual one.
    func dataFolder(in arguments: [String]) -> String? {
        arguments.first { $0.hasPrefix(flag + "=") }.map { String($0.dropFirst(flag.count + 1)) }
    }
}
