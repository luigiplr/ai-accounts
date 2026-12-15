import SwiftUI

@main
struct AIAccountsApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @AppStorage("onboarded") private var onboarded = false

    var body: some Scene {
        Window("AI Accounts", id: "main") {
            ContentView()
                .environmentObject(delegate.model)
                .environmentObject(Updater.shared)
        }
        .defaultPosition(.center)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 960, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Updater.shared.check(force: true) }
            }
            CommandGroup(after: .appSettings) {
                Button("Uninstall AI Accounts…") { delegate.confirmUninstall() }
            }
            CommandGroup(after: .appSettings) {
                Button("Setup Assistant…") { onboarded = false }
                    .disabled(!onboarded)
            }
            CommandGroup(before: .toolbar) {
                DockOptionsCommand(model: delegate.model, enabled: onboarded)
            }
            CommandGroup(replacing: .help) {
                Link("AI Accounts Help", destination: URL(string: "https://github.com/luigiplr/ai-accounts#readme")!)
            }
        }
        MenuBarScene(model: delegate.model)
        Settings { SettingsView() }
    }
}

/// View → Dock Options…: brings the main window back if it was closed, with the
/// Dock options open over it.
private struct DockOptionsCommand: View {
    @ObservedObject var model: Model
    let enabled: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Dock Options…") {
            model.showingDockOptions = true
            openWindow(id: "main")
        }
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .disabled(!enabled || !model.hasApp)
    }
}

/// Handles links. A link (a Claude sign-in, or a launcher handing over an
/// account) never brings up the main window: a sign-in gets only the small
/// picker, a hand-over nothing at all. When the app was started just for a
/// link, it quits once the link is dealt with.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    private var launching = true
    private var linkOnly = false
    private var busy = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        Updater.shared.check()
        // The menu bar icon, switcher, Dock menu and Shortcuts (Reach.swift).
        Reach.start(model: model, background: { [weak self] in self?.runInBackground($0) },
                    showMain: { [weak self] in self?.linkOnly = false })
        if LoginItems.launchedAtLogin { runInBackground { await LoginItems.openAccounts(self.model) } }
        // Opens roomy the first time; after that macOS keeps whatever size was chosen.
        DispatchQueue.main.async {
            guard !UserDefaults.standard.bool(forKey: "sizedWindow"),
                  let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.canBecomeMain }) else { return }
            UserDefaults.standard.set(true, forKey: "sizedWindow")
            let size = NSSize(width: 960, height: 740)
            guard let screen = window.screen?.visibleFrame,
                  window.frame.width < size.width || window.frame.height < size.height else { return }
            window.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2,
                                   width: min(size.width, screen.width), height: min(size.height, screen.height)),
                            display: true, animate: false)
        }
        // Links that start the app arrive around now; give them a moment.
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            launching = false
            if linkOnly { hideMainWindows() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, self.linkOnly, let window = note.object as? NSWindow, !(window is NSPanel), window.canBecomeMain else { return }
                window.orderOut(nil)
            }
        }
        // `-ScreenshotLink <url>` shows the picker for a link and sends it nowhere
        // (scripts/screenshots.sh).
        if let link = UserDefaults.standard.string(forKey: "ScreenshotLink").flatMap(URL.init(string:)) {
            linkOnly = true
            hideMainWindows()
            Task { _ = await LinkPanel.ask(link, model: model) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if launching { linkOnly = true; hideMainWindows() }
        for url in urls {
            if url.scheme == Launcher.scheme {
                // A launcher handing over an account whose copy needs preparing.
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let name = items.first { $0.name == "account" }?.value
                let provider = items.first { $0.name == "provider" }?.value
                if let name { track { await self.model.openAndWait(named: name, provider: provider) } }
            } else if Router.schemes.contains(url.scheme ?? "") {
                track { await self.model.route(url) }
            }
        }
    }

    /// Clicking the app again shows its window, even after a link-only start.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        linkOnly = false
        for window in NSApp.windows where !(window is NSPanel) && window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
        }
        return true
    }

    /// Asks, then removes everything AI Accounts added (Model.uninstall).
    func confirmUninstall() {
        let alert = NSAlert()
        alert.messageText = "Uninstall AI Accounts?"
        alert.informativeText = "This removes the account launchers, their Dock icons and stacks, and the app's copies of Claude, ChatGPT and Kimi, and gives sign-in links back to the apps. Then drag AI Accounts to the Trash."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Uninstall and Trash Account Data")
        alert.addButton(withTitle: "Cancel")
        alert.buttons[1].hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn: LoginItems.setAppOpensAtLogin(false); model.uninstall(deleteData: false)
        case .alertSecondButtonReturn: LoginItems.setAppOpensAtLogin(false); model.uninstall(deleteData: true)
        default: break
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !linkOnly && !Reach.staysInBackground
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { DockMenu.make(model) }

    /// Runs work from a login or a shortcut as a link's is run: without the window
    /// when it's what started the app.
    func runInBackground(_ work: @escaping @MainActor () async -> Void) {
        if launching { linkOnly = true; hideMainWindows() }
        track(work)
    }

    func applicationDidBecomeActive(_ notification: Notification) { Updater.shared.check() }

    private func hideMainWindows() {
        for window in NSApp.windows where !(window is NSPanel) && window.canBecomeMain { window.orderOut(nil) }
        Reach.updateDockIcon()
    }

    /// Runs a link's work, and quits afterwards if the app started only for links.
    private func track(_ work: @escaping @MainActor () async -> Void) {
        busy += 1
        Task {
            await work()
            busy -= 1
            // With the menu bar icon on, it stays in the background instead.
            if linkOnly, busy == 0, !Reach.staysInBackground { NSApp.terminate(nil) }
        }
    }
}
