import AppKit
import Combine

struct Account: Identifiable, Equatable {
    let name: String
    let launcher: URL
    let icon: NSImage
    var id: String { name }
    var isPersonal: Bool { name == Launcher.personalName }
    var data: URL { isPersonal ? Paths.personalData : Paths.data(named: name) }
    var dataKey: String { data.standardizedFileURL.path }
}

@MainActor
final class Model: ObservableObject {
    @Published private(set) var accounts: [Account] = []
    @Published private(set) var running: [String: NSRunningApplication] = [:]
    @Published private(set) var claudeInstalled = Paths.claudeApp != nil
    @Published private(set) var inDock = false
    @Published private(set) var folderInDock = false
    @Published var error: String?

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == Paths.claudeBundleID else { return }
                MainActor.assumeIsolated { self?.refreshRunning() }
            })
        }
        load()
    }

    func load() {
        claudeInstalled = Paths.claudeApp != nil
        guard claudeInstalled else { return }
        moveOldLaunchers()
        do {
            try FileManager.default.createDirectory(at: Paths.launchers, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: Paths.launcher(named: Launcher.personalName).path) {
                try Launcher.write(name: Launcher.personalName, logo: nil)
            }
            scan()
            // Launchers made by an older version, or by hand, get this version's script.
            for account in accounts where Launcher.isStale(name: account.name) {
                try Launcher.write(name: account.name, logo: nil)
            }
            scan()
            // Claude updating a copy drops its badge; put it back. (The launcher does
            // too, but it may lack App Management where this app has it.)
            for account in accounts where !account.isPersonal {
                let clone = Paths.clone(named: account.name)
                let fm = FileManager.default
                if fm.fileExists(atPath: clone.path), !fm.fileExists(atPath: clone.appending(path: "Icon\r").path) {
                    let icns = account.launcher.appending(path: "Contents/Resources/AppIcon.icns")
                    NSWorkspace.shared.setIcon(NSImage(contentsOf: icns), forFile: clone.path)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        refreshRunning()
        refreshDock()
        Router.claim()
    }

    /// The launchers folder was "Claude Accounts" before the rename. Moves it, once,
    /// unless an account is running from it, and moves its Dock tiles along.
    private func moveOldLaunchers() {
        let fm = FileManager.default
        let old = Paths.oldLaunchers, new = Paths.launchers
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        let inUse = NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path.hasPrefix(old.path + "/") == true }
        guard !inUse else { return }
        do {
            try fm.moveItem(at: old, to: new)
            Dock.repath(from: old, to: new)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func scan() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: Paths.launchers, includingPropertiesForKeys: nil)) ?? []
        accounts = urls.compactMap { url -> Account? in
            guard url.pathExtension == "app",
                  let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist")) as? [String: Any],
                  (info["CFBundleIdentifier"] as? String)?.hasPrefix(Paths.launcherIDPrefix) == true
            else { return nil }
            let fallback = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "Claude ", with: "")
            let name = info["ClaudeAccountName"] as? String ?? fallback
            let icon = NSImage(contentsOf: url.appending(path: "Contents/Resources/AppIcon.icns"))
                ?? NSWorkspace.shared.icon(forFile: url.path)
            return Account(name: name, launcher: url, icon: icon)
        }
        .sorted { a, b in
            a.isPersonal != b.isPersonal ? a.isPersonal : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func refreshRunning() { running = Instances.running() }

    private func refreshDock() {
        inDock = Dock.hasApps(accounts.map(\.launcher))
        folderInDock = Dock.hasFolder(Paths.launchers)
    }

    func isRunning(_ account: Account) -> Bool { running[account.dataKey] != nil }

    func open(_ account: Account) {
        Task { await openAndWait(account) }
    }

    /// Opens an account, or brings it forward when it's open already.
    func openAndWait(_ account: Account) async {
        if let app = running[account.dataKey] {
            app.activate()
            return
        }
        Router.claim()
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        do {
            if account.isPersonal {
                guard let claude = Paths.claudeApp else { return }
                _ = try await NSWorkspace.shared.openApplication(at: claude, configuration: config)
                return
            }
            // This app prepares the copy itself, so the launcher's script never has to
            // change an app bundle (which would need App Management for bash).
            config.arguments = ["--user-data-dir=\(account.data.path)"]
            let clone = try await Launcher.prepareClone(name: account.name)
            _ = try await NSWorkspace.shared.openApplication(at: clone, configuration: config)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func openAndWait(named name: String) async {
        if accounts.isEmpty { load() }
        if let account = accounts.first(where: { $0.name == name }) { await openAndWait(account) }
    }

    /// Passes a Claude link to the account it's for: the only open one, or the one
    /// picked in the link picker.
    func route(_ url: URL) async {
        if accounts.isEmpty { load() }
        refreshRunning()
        let targets = Router.targets(in: self)
        let open = targets.filter(isRunning)
        if open.count == 1, let only = open.first {
            await Router.send(url, to: only, model: self)
        } else if let picked = await LinkPanel.ask(url, model: self) {
            await Router.send(url, to: picked, model: self)
        }
    }

    func quit(_ account: Account) { running[account.dataKey]?.terminate() }

    func showData(_ account: Account) {
        let fm = FileManager.default
        if fm.fileExists(atPath: account.data.path) {
            NSWorkspace.shared.activateFileViewerSelecting([account.data])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([account.launcher])
        }
    }

    /// Why a name can't be used, or nil when it can.
    func problem(with name: String, editing: Account? = nil) -> String? {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return "" }
        if n.contains("/") || n.contains(":") || n.hasPrefix(".") { return "Use letters, numbers and spaces." }
        if editing == nil, accounts.contains(where: { $0.name.caseInsensitiveCompare(n) == .orderedSame }) {
            return "There's already an account called \(n)."
        }
        return nil
    }

    func add(name: String, logo: NSImage) -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces)
        do {
            try Launcher.write(name: n, logo: logo)
        } catch {
            self.error = error.localizedDescription
            return false
        }
        scan()
        if inDock { Dock.pin(accounts.map(\.launcher)) }
        refreshDock()
        return true
    }

    func changeLogo(_ account: Account, to logo: NSImage) {
        do { try Launcher.write(name: account.name, logo: logo) } catch { self.error = error.localizedDescription }
        scan()
        if inDock { Dock.pin(accounts.map(\.launcher)) } // the Dock rereads the icon on restart
    }

    func remove(_ account: Account, deleteData: Bool) {
        guard !account.isPersonal, !isRunning(account) else { return }
        if inDock { Dock.unpin([account.launcher]) }
        do { try Launcher.remove(name: account.name, deleteData: deleteData) } catch { self.error = error.localizedDescription }
        scan()
        refreshDock()
    }

    func setInDock(_ on: Bool) {
        let urls = accounts.map(\.launcher)
        on ? Dock.pin(urls) : Dock.unpin(urls)
        refreshDock()
    }

    func setFolderInDock(_ on: Bool) {
        on ? Dock.addFolder(Paths.launchers) : Dock.removeFolder(Paths.launchers)
        refreshDock()
    }
}
