import AppKit

/// Where the launchers go.
///
/// ~/Applications/AI Accounts holds a folder per provider (Claude, ChatGPT…), so
/// each can be its own stack in the Dock, and the hidden copies of the apps in
/// .instances.
enum Paths {
    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// True for a demo in a throwaway home folder (scripts/screenshots.sh). The
    /// Dock and link handlers belong to the Mac's user, not the home folder, so a
    /// demo leaves them alone.
    static let isThrowawayHome = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] != nil

    /// Where launchers lived before the app was renamed AI Accounts.
    static var oldLaunchers: URL { home.appending(path: "Applications/Claude Accounts", directoryHint: .isDirectory) }

    static var launchers: URL { home.appending(path: "Applications/AI Accounts", directoryHint: .isDirectory) }
    static var instances: URL { launchers.appending(path: ".instances", directoryHint: .isDirectory) }

    /// One provider's launchers: the folder its Dock stack shows.
    static func folder(_ provider: Provider) -> URL {
        launchers.appending(path: provider.name, directoryHint: .isDirectory)
    }

    /// Where a hidden account's launcher waits: out of its provider's folder, so
    /// out of the Dock stack too, and in a dot folder Finder doesn't show.
    static func hidden(_ provider: Provider) -> URL {
        launchers.appending(path: ".hidden/\(provider.name)", directoryHint: .isDirectory)
    }

    /// Where a launcher showing this title goes. A renamed account's launcher is
    /// found by its key instead (`Launcher.url(for:provider:)`).
    static func launcher(named name: String, provider: Provider) -> URL {
        folder(provider).appending(path: "\(provider.name) \(name).app", directoryHint: .isDirectory)
    }

    /// An account's own copy of its app, which wears the account's badge. Named by
    /// the account's key, so it never moves.
    static func clone(named name: String, provider: Provider) -> URL {
        instances.appending(path: "\(provider.name) \(name).app", directoryHint: .isDirectory)
    }
}
