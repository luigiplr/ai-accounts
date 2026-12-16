import AppKit
import Combine
import CoreServices

struct Account: Identifiable, Equatable {
    /// The name it was added under, which never changes: it picks the data folder
    /// and the copy of the app (see Launcher).
    let key: String
    /// The name it shows, which can be changed.
    let title: String
    let provider: Provider
    let launcher: URL
    let icon: NSImage
    /// The website its logo came from, when one was given.
    var website: String?
    /// Hidden from the menu bar and the Dock: its launcher waits in `Paths.hidden`,
    /// and only this window lists it, dimmed.
    var hidden = false
    var id: String { "\(provider.id)/\(key)" }
    var isPersonal: Bool { key == Launcher.personalName }
    /// The logo on its badge, if it has one.
    var logo: NSImage? { Launcher.logo(of: launcher).flatMap(NSImage.init(contentsOf:)) }
    /// Only providers that keep accounts apart have accounts, so this is always set.
    var data: URL { provider.data(for: key) ?? Paths.home }
    var dataKey: String { data.standardizedFileURL.path }
}

@MainActor
final class Model: ObservableObject {
    @Published private(set) var accounts: [Account] = []
    @Published private(set) var running: [String: NSRunningApplication] = [:]
    /// The providers that can have accounts here: available and installed.
    @Published private(set) var ready: [Provider] = Model.readyProviders()
    @Published private(set) var inDock = false
    @Published private(set) var folderInDock = false
    @Published var error: String?
    /// The Dock options sheet, which the View menu can open too.
    @Published var showingDockOptions = false
    /// Accounts hidden from the menu bar and the Dock. Everything else that lists
    /// accounts uses `accounts`; the main window lists these too, dimmed.
    @Published private(set) var hiddenAccounts: [Account] = []

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard Provider.with(bundleID: app?.bundleIdentifier) != nil else { return }
                MainActor.assumeIsolated { self?.refreshRunning() }
            })
        }
        load()
    }

    private static func readyProviders() -> [Provider] { Provider.all.filter { $0.isAvailable && $0.isInstalled } }

    /// True when at least one provider's app is installed.
    var hasApp: Bool { !ready.isEmpty }

    func load() {
        ready = Self.readyProviders()
        guard hasApp else { return }
        moveOldLaunchers()
        moveIntoProviderFolders()
        Dock.pruneMissing()
        let fm = FileManager.default
        do {
            for provider in ready where Launcher.locate(Launcher.personalName, provider: provider) == nil
                && !Self.launchers(in: Paths.hidden(provider), provider: provider).contains(where: { $0.isPersonal }) {
                try Launcher.write(name: Launcher.personalName, provider: provider, logo: nil)
            }
            scan()
            // Launchers made by an older version, or by hand, get this version's script.
            for account in accounts where Launcher.isStale(name: account.key, provider: account.provider) {
                try Launcher.write(name: account.key, provider: account.provider, logo: nil)
            }
            scan()
            // An app updating a copy drops its badge; put it back. (The launcher does
            // too, but it may lack App Management where this app has it.)
            for account in accounts where account.provider.separation?.ownCopy == true {
                let clone = Paths.clone(named: account.key, provider: account.provider)
                if fm.fileExists(atPath: clone.path), !fm.fileExists(atPath: clone.appending(path: "Icon\r").path) {
                    let icns = account.launcher.appending(path: "Contents/Resources/AppIcon.icns")
                    NSWorkspace.shared.setIcon(NSImage(contentsOf: icns), forFile: clone.path)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        refreshRunning()
        syncStacks()
        refreshDock()
        Router.claim()
    }

    /// The launchers folder was "Claude Accounts" before the rename. Moves it, once,
    /// unless an account is running from it, and moves its Dock tiles along.
    private func moveOldLaunchers() {
        let fm = FileManager.default
        let old = Paths.oldLaunchers, new = Paths.launchers
        guard fm.fileExists(atPath: old.path) else { return }
        do {
            try fm.createDirectory(at: new, withIntermediateDirectories: true)
            var moves: [(from: URL, to: URL)] = []
            // The launchers are scripts that exit straight away, so they always move.
            for item in try fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil) where item.lastPathComponent != ".instances" {
                let target = new.appending(path: item.lastPathComponent)
                guard !fm.fileExists(atPath: target.path) else { continue }
                try fm.moveItem(at: item, to: target)
                moves.append((item, target))
            }
            if Dock.hasFolder(old) { moves.append((old, new)) }
            Dock.repath(moves)
            // The copies of each app wait while one of them is running, and move (or,
            // if new ones exist already, go) the next time this app opens.
            let oldCopies = old.appending(path: ".instances", directoryHint: .isDirectory)
            if fm.fileExists(atPath: oldCopies.path) {
                let inUse = NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path.hasPrefix(oldCopies.path + "/") == true }
                if !inUse {
                    if fm.fileExists(atPath: Paths.instances.path) { try fm.removeItem(at: oldCopies) }
                    else { try fm.moveItem(at: oldCopies, to: Paths.instances) }
                }
            }
            if (try? fm.contentsOfDirectory(atPath: old.path))?.filter({ $0 != ".DS_Store" }).isEmpty == true {
                try fm.removeItem(at: old)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Launchers sat at the top of the folder before each provider had its own.
    /// Moves them, once, into their provider's folder, with their Dock tiles; a Dock
    /// stack of the whole folder becomes the Claude stack. The launchers are small
    /// scripts that exit straight away, so moving them never disturbs an open account.
    private func moveIntoProviderFolders() {
        let fm = FileManager.default
        let root = Paths.launchers
        let loose = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var moves: [(from: URL, to: URL)] = []
        do {
            for app in loose {
                guard let provider = Self.provider(ofLauncher: app) else { continue }
                let folder = Paths.folder(provider)
                let moved = folder.appending(path: app.lastPathComponent, directoryHint: .isDirectory)
                guard !fm.fileExists(atPath: moved.path) else { continue }
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try fm.moveItem(at: app, to: moved)
                LSRegisterURL(app as CFURL, false)
                LSRegisterURL(moved as CFURL, true)
                moves.append((app, moved))
            }
        } catch {
            self.error = error.localizedDescription
        }
        // Launchers were only ever Claude's before.
        if Dock.hasFolder(root) { moves.append((root, Paths.folder(.claude))) }
        Dock.repath(moves)
    }

    /// Which provider a launcher made by this app opens, from its bundle ID.
    private static func provider(ofLauncher url: URL) -> Provider? {
        guard url.pathExtension == "app",
              let id = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist"))?["CFBundleIdentifier"] as? String
        else { return nil }
        return Provider.all.first { id.hasPrefix($0.launcherIDPrefix) }
    }

    private func scan() {
        let providers = Provider.all.filter(\.isAvailable)
        accounts = providers.flatMap { Self.launchers(in: Paths.folder($0), provider: $0) }
        hiddenAccounts = providers.flatMap { Self.launchers(in: Paths.hidden($0), provider: $0) }
            .map { var a = $0; a.hidden = true; return a }
    }

    /// The accounts whose launchers are in a folder, the first account first.
    private static func launchers(in folder: URL, provider: Provider) -> [Account] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { Self.provider(ofLauncher: $0) == provider }.map { url -> Account in
            let key = Launcher.key(of: url, provider: provider)
            let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist"))
            let icon = NSImage(contentsOf: url.appending(path: "Contents/Resources/AppIcon.icns"))
                ?? NSWorkspace.shared.icon(forFile: url.path)
            return Account(key: key, title: info?[Launcher.titleKey] as? String ?? key, provider: provider,
                           launcher: url, icon: icon, website: info?[Launcher.websiteKey] as? String)
        }
        .sorted(by: listOrder)
    }

    private static func listOrder(_ a: Account, _ b: Account) -> Bool {
        a.isPersonal != b.isPersonal ? a.isPersonal : a.title.localizedStandardCompare(b.title) == .orderedAscending
    }

    /// One app's accounts for the main window: hidden ones too, in their places.
    func listed(_ provider: Provider) -> [Account] {
        (accounts + hiddenAccounts).filter { $0.provider == provider }.sorted(by: Self.listOrder)
    }

    /// The apps the main window has a card for: those with any account, hidden or not.
    var providersListed: [Provider] {
        Provider.all.filter { p in (accounts + hiddenAccounts).contains { $0.provider == p } }
    }

    /// The providers that have accounts, in order: one Dock stack each.
    var providersInUse: [Provider] { Provider.all.filter { p in accounts.contains { $0.provider == p } } }

    func refreshRunning() { running = Instances.running() }

    private func refreshDock() {
        inDock = Dock.hasApps(accounts.map(\.launcher))
        folderInDock = Dock.hasStacks(stackGroups)
    }

    /// Each app with accounts: its launcher folder and its launchers.
    var stackGroups: [(folder: URL, launchers: [URL])] {
        providersInUse.map { p in (Paths.folder(p), accounts.filter { $0.provider == p }.map(\.launcher)) }
    }

    /// Keeps the entries by Downloads in step with the accounts (a stack or a single
    /// launcher per app), when they're in use at all.
    private func syncStacks() {
        let groups = stackGroups
        let present = Set(groups.flatMap { [$0.folder] + $0.launchers }.map(\.path))
        guard Dock.anyOthers(at: present) else { return }
        Dock.placeStacks(groups)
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
        let provider = account.provider
        guard let separation = provider.separation, let app = provider.app else {
            error = LauncherError.notInstalled(provider).localizedDescription
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        do {
            if account.isPersonal {
                // The usual data folder: no flag and no extra environment. With a logo,
                // from its own copy, so the Dock shows the badge while it's open.
                let badged = Launcher.runsFromCopy(account.key, provider: provider)
                let target = badged ? try await Launcher.prepareClone(name: account.key, provider: provider) : app
                _ = try await NSWorkspace.shared.openApplication(at: target, configuration: config)
                return
            }
            config.arguments = separation.arguments(account.data)
            config.environment = separation.environment(account.data)
            try separation.makeFolders(account.data)
            // This app prepares the copy itself, so the launcher's script never has to
            // change an app bundle (which would need App Management for bash).
            let target = separation.ownCopy ? try await Launcher.prepareClone(name: account.key, provider: provider) : app
            _ = try await NSWorkspace.shared.openApplication(at: target, configuration: config)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Opens the account a launcher handed over, by its key. Launchers from before
    /// providers don't say which; those are Claude's.
    func openAndWait(named key: String, provider id: String?) async {
        if accounts.isEmpty { load() }
        let provider = Provider.all.first { $0.id == id } ?? .claude
        if let account = accounts.first(where: { $0.key == key && $0.provider == provider }) { await openAndWait(account) }
    }

    /// Passes a sign-in link to the account it's for: the only open one, or the one
    /// picked in the link picker.
    func route(_ url: URL) async {
        if accounts.isEmpty { load() }
        refreshRunning()
        let targets = Router.targets(for: url, in: self)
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

    /// Why a name can't be used for these providers, or nil when it can. When
    /// `renaming` an account, its own names don't count.
    ///
    /// A name can't be another account's title, nor its key: a new account under a
    /// renamed account's first name would share its data folder.
    func problem(with name: String, for providers: [Provider], renaming: Account? = nil) -> String? {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return "" }
        if n.contains("/") || n.contains(":") || n.hasPrefix(".") { return "Use letters, numbers and spaces." }
        func same(_ s: String) -> Bool { s.caseInsensitiveCompare(n) == .orderedSame }
        let others = (accounts + hiddenAccounts).filter { providers.contains($0.provider) && $0.id != renaming?.id }
        if let taken = others.first(where: { same($0.title) }) {
            return providers.count > 1
                ? "There's already a \(taken.provider.name) account called \(n)."
                : "There's already an account called \(n)."
        }
        if let taken = others.first(where: { same($0.key) }) {
            return "\(taken.title) was first called \(taken.key), so that name stays with it."
        }
        return nil
    }

    /// Adds one account per provider, with the same name and logo.
    func add(name: String, providers: [Provider], logo: NSImage, website: String = "") -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces)
        do {
            for provider in providers { try Launcher.write(name: n, provider: provider, logo: logo, title: n, website: website) }
        } catch {
            self.error = error.localizedDescription
            scan()
            return false
        }
        let stacks = folderInDock
        scan()
        if inDock { Dock.pin(accounts.map(\.launcher)) }
        if stacks { Dock.placeStacks(stackGroups) }
        refreshDock()
        syncLinks()
        return true
    }

    /// Accounts were added or removed: launchers take their app's links back only
    /// while that app has more than one account, and the handlers follow.
    private func syncLinks() {
        for account in accounts where Launcher.isStale(name: account.key, provider: account.provider) {
            try? Launcher.write(name: account.key, provider: account.provider, logo: nil)
        }
        Router.claim()
    }

    enum LogoEdit { case keep, set(NSImage), remove }

    /// Changes an account's name, logo and website. Its data, sign-in and copy of the
    /// app stay where they are: a new name moves only its launcher, and its Dock tiles
    /// follow. The first account without a logo goes back to the plain app.
    func edit(_ account: Account, title: String, logo: LogoEdit, website: String) {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard problem(with: t, for: [account.provider], renaming: account) == nil else { return }
        let provider = account.provider
        var newLogo: NSImage?, clearLogo = false
        switch logo {
        case .keep: break
        case .set(let image): newLogo = image
        case .remove: clearLogo = true
        }
        do {
            if t != account.title, let move = try Launcher.move(name: account.key, provider: provider, to: t) {
                NSWorkspace.shared.noteFileSystemChanged(move.to.deletingLastPathComponent().path)
                Dock.repath([move])
            }
            try Launcher.write(name: account.key, provider: provider, logo: newLogo, clearLogo: clearLogo,
                               title: t, website: website.trimmingCharacters(in: .whitespaces))
            // Its copy isn't needed any more, unless it's running from it right now.
            if clearLogo, account.isPersonal {
                let clone = Paths.clone(named: account.key, provider: provider)
                let inUse = NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.standardizedFileURL == clone.standardizedFileURL }
                if !inUse, FileManager.default.fileExists(atPath: clone.path) {
                    LSRegisterURL(clone as CFURL, false)
                    try FileManager.default.removeItem(at: clone)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        scan()
        if inDock, newLogo != nil || clearLogo { Dock.pin(accounts.map(\.launcher)) } // the Dock rereads the icon on restart
        refreshDock()
    }

    func remove(_ account: Account, deleteData: Bool) {
        guard !account.isPersonal, !isRunning(account) else { return }
        unlink(account, deleteData: deleteData)
    }

    /// Takes an account out of the menu bar and the Dock: its launcher moves to
    /// `Paths.hidden`, so its tile, its place in the stack and its links go. Its
    /// data, sign-in and copy of the app stay, and it can still be opened here.
    func hide(_ account: Account) {
        guard !account.hidden else { return }
        let fm = FileManager.default
        let target = Paths.hidden(account.provider).appending(path: account.launcher.lastPathComponent, directoryHint: .isDirectory)
        Dock.unpin([account.launcher])
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: account.launcher, to: target)
            LSRegisterURL(account.launcher as CFURL, false)
        } catch {
            self.error = error.localizedDescription
        }
        launchersChanged(account.provider)
    }

    /// Puts a hidden account back in the menu bar and, when the accounts are there,
    /// the Dock.
    func unhide(_ account: Account) {
        guard account.hidden else { return }
        let fm = FileManager.default
        let target = Paths.folder(account.provider).appending(path: account.launcher.lastPathComponent, directoryHint: .isDirectory)
        let pinned = inDock, stacks = folderInDock
        do {
            guard !fm.fileExists(atPath: target.path) else { throw LauncherError.taken(account.title) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: account.launcher, to: target)
            LSRegisterURL(target as CFURL, true)
            if Launcher.isStale(name: account.key, provider: account.provider) {
                try Launcher.write(name: account.key, provider: account.provider, logo: nil)
            }
        } catch {
            self.error = error.localizedDescription
        }
        scan()
        if pinned { Dock.pin(accounts.map(\.launcher)) }
        if stacks { Dock.placeStacks(stackGroups) }
        refreshDock()
        syncLinks()
    }

    private func unlink(_ account: Account, deleteData: Bool) {
        // Its Dock tile goes whether or not the accounts are pinned as a set.
        Dock.unpin([account.launcher])
        do {
            // Launcher.remove finds launchers in the provider's folder, not hidden ones.
            if account.hidden {
                LSRegisterURL(account.launcher as CFURL, false)
                try FileManager.default.removeItem(at: account.launcher)
            }
            try Launcher.remove(name: account.key, provider: account.provider, deleteData: deleteData)
        } catch {
            self.error = error.localizedDescription
        }
        launchersChanged(account.provider)
    }

    /// A launcher left a provider's folder: an app left with none loses its folder
    /// and its Dock stack, and the rest follows.
    private func launchersChanged(_ provider: Provider) {
        let folder = Paths.folder(provider)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { $0.hasSuffix(".app") } ?? []
        if left.isEmpty {
            Dock.removeFolders([folder])
            try? FileManager.default.removeItem(at: folder)
        }
        scan()
        syncStacks()
        refreshDock()
        syncLinks()
    }

    /// Takes away everything AI Accounts put on this Mac except the apps' data:
    /// the launchers and copies, their Dock tiles and stacks, and the link handlers,
    /// which go back to each app. Each account's chats and sign-in stay in its data
    /// folder unless `deleteData`, which moves the extra accounts' folders to the Trash.
    func uninstall(deleteData: Bool) {
        let fm = FileManager.default
        Dock.unpin(accounts.map(\.launcher))
        Dock.removeFolders(Provider.all.map(Paths.folder) + [Paths.launchers, Paths.oldLaunchers])
        if deleteData {
            for account in accounts + hiddenAccounts where !account.isPersonal {
                if let data = account.provider.data(for: account.key), fm.fileExists(atPath: data.path) {
                    try? fm.trashItem(at: data, resultingItemURL: nil)
                }
            }
        }
        for url in (accounts + hiddenAccounts).map(\.launcher) { LSRegisterURL(url as CFURL, false) }
        try? fm.removeItem(at: Paths.launchers)
        Dock.pruneMissing()
        Router.release()
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        NSApp.terminate(nil)
    }

    func setInDock(_ on: Bool) {
        let urls = accounts.map(\.launcher)
        on ? Dock.pin(urls) : Dock.unpin(urls)
        // Set from the choice, not read back: the Dock rewrites its preferences while
        // it restarts, and reading them then can show the other option as off too.
        inDock = on
    }

    /// A stack by Downloads for each provider that has accounts.
    func setFolderInDock(_ on: Bool) {
        on ? Dock.placeStacks(stackGroups) : Dock.removeStacks(stackGroups)
        folderInDock = on
    }
}
