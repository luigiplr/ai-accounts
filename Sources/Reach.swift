import AppKit
import Combine
import SwiftUI

/// The ways to reach accounts without the main window: the menu bar icon, the
/// quick switcher, the Dock icon's menu, Shortcuts and opening at login. This is
/// where they meet the app delegate, so App.swift only has to call in.
///
/// While the menu bar icon is on, closing the window leaves the app running in the
/// background: the Dock icon shows only while one of its windows is open.
@MainActor
enum Reach {
    /// The settings, as UserDefaults keys (Settings.swift).
    enum Key {
        static let menuBarIcon = "menuBarIcon"
        static let quickSwitcher = "quickSwitcher"
        static let quickSwitcherShortcut = "quickSwitcherShortcut"
    }

    private(set) static var model: Model?
    /// Runs work the way a link does: in the background when it started the app
    /// (AppDelegate.runInBackground).
    private static var background: ((@escaping @MainActor () async -> Void) -> Void)?
    /// Brings up the main window, even after a start in the background.
    private static var showMain: (() -> Void)?
    private static var observers: [NSObjectProtocol] = []
    private static var accountsWatch: AnyCancellable?

    static var menuBarIconOn: Bool { setting(Key.menuBarIcon) }

    /// A switch that's on until turned off.
    static func setting(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) == nil || UserDefaults.standard.bool(forKey: key)
    }

    /// True when the app keeps running with no window open.
    static var staysInBackground: Bool { menuBarIconOn }

    static func start(model: Model,
                      background: @escaping (@escaping @MainActor () async -> Void) -> Void,
                      showMain: @escaping () -> Void) {
        self.model = model
        self.background = background
        self.showMain = showMain
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willCloseNotification,
                     NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { updateDockIcon() }
            })
        }
        observers.append(center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                QuickSwitcher.syncHotKey()
                updateDockIcon()
            }
        })
        // Shortcuts and Siri learn the account names for their phrases.
        accountsWatch = model.$accounts
            .map { $0.map(\.id) }
            .removeDuplicates()
            .sink { _ in AccountShortcuts.updateAppShortcutParameters() }
        QuickSwitcher.syncHotKey()
        // For screenshots in a throwaway home: `-ScreenshotSwitcher YES` opens the
        // switcher, `-ScreenshotMenuBar YES` the menu bar panel and
        // `-ScreenshotSettings YES` Settings at launch; `-ScreenshotAppearance
        // light|dark` picks the look.
        let defaults = UserDefaults.standard
        if let look = defaults.string(forKey: "ScreenshotAppearance") {
            NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua)
        }
        if defaults.bool(forKey: "ScreenshotSwitcher") {
            Task { try? await Task.sleep(for: .seconds(1)); QuickSwitcher.show(query: defaults.string(forKey: "ScreenshotQuery") ?? "") }
        }
        if defaults.bool(forKey: "ScreenshotSettings") {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "Settings"
            window.styleMask.remove([.resizable, .miniaturizable])
            window.isReleasedWhenClosed = false
            window.center()
            window.orderFrontRegardless()
        }
        if defaults.bool(forKey: "ScreenshotMenuBar") {
            Task { try? await Task.sleep(for: .seconds(1)); MenuBarIcon.showForScreenshot(model: model) }
        }
    }

    /// `-ScreenshotOpen <name>` shows that account as open, for screenshots.
    private static let pretendOpen = UserDefaults.standard.string(forKey: "ScreenshotOpen")

    /// Whether an account is open, as the menu bar and switcher show it.
    static func isOpen(_ account: Account) -> Bool {
        model?.isRunning(account) == true || account.title == pretendOpen
    }

    /// Runs work for Shortcuts, Siri or a login, without bringing up the window
    /// when that's what started the app.
    static func run(_ work: @escaping @MainActor () async -> Void) {
        if let background { background(work) } else { Task { await work() } }
    }

    /// Shows the main window and the Dock icon.
    static func showApp() {
        NSApp.setActivationPolicy(.regular)
        showMain?()
        NSApp.activate()
    }

    /// The Dock icon shows while a window is open (or minimised), or always when
    /// the app doesn't stay in the background. Checked a moment after windows
    /// change, once they've settled.
    static func updateDockIcon() {
        DispatchQueue.main.async {
            // Document windows only: not panels, the menu bar's or the switcher's.
            let windowOpen = NSApp.windows.contains { window in
                !(window is NSPanel) && window.level == .normal && (window.isVisible || window.isMiniaturized)
            }
            let policy: NSApplication.ActivationPolicy = windowOpen || !staysInBackground ? .regular : .accessory
            guard NSApp.activationPolicy() != policy else { return }
            NSApp.setActivationPolicy(policy)
        }
    }
}

extension Notification.Name {
    /// Asks the main window to show the Add Account sheet.
    static let addAccount = Notification.Name("AIAccountsAddAccount")
}
