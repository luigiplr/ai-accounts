import AppKit

/// Where Claude Desktop lives and where the launchers and their data go.
enum Paths {
    static let claudeBundleID = "com.anthropic.claudefordesktop"
    static let launcherIDPrefix = "local.claude-launcher."

    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// Claude Desktop, wherever Launch Services knows it from (usually /Applications).
    static var claudeApp: URL? {
        let standard = URL(fileURLWithPath: "/Applications/Claude.app")
        if FileManager.default.fileExists(atPath: standard.path) { return standard }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: claudeBundleID)
            .flatMap { $0.path.contains("/AI Accounts/.instances/") ? nil : $0 }
    }

    /// Where launchers lived before the app was renamed AI Accounts.
    static var oldLaunchers: URL { home.appending(path: "Applications/Claude Accounts", directoryHint: .isDirectory) }

    static var launchers: URL { home.appending(path: "Applications/AI Accounts", directoryHint: .isDirectory) }
    static var instances: URL { launchers.appending(path: ".instances", directoryHint: .isDirectory) }

    static func launcher(named name: String) -> URL {
        launchers.appending(path: "Claude \(name).app", directoryHint: .isDirectory)
    }

    static func clone(named name: String) -> URL {
        instances.appending(path: "Claude \(name).app", directoryHint: .isDirectory)
    }

    /// Each extra account's data folder, next to Claude's own.
    static func data(named name: String) -> URL {
        home.appending(path: "Library/Application Support/Claude-\(name)", directoryHint: .isDirectory)
    }

    static var personalData: URL {
        home.appending(path: "Library/Application Support/Claude", directoryHint: .isDirectory)
    }
}
