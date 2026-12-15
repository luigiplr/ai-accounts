import Foundation

// Checked 2026-12-15 with Cursor 3.34.23 (build 3.34.23, commit 33714e40), the latest:
// its update feed (api2.cursor.sh/updates) offers nothing newer. Downloaded from
// https://api2.cursor.sh/updates/download/golden/darwin-arm64/cursor/3.34 (linked from
// cursor.com/download), which serves GrokBuild-darwin-arm64.dmg.

extension Provider {
    /// Cursor, Anysphere's VS Code fork (Electron, not sandboxed), bundle ID
    /// com.todesktop.230313mzl4w4u92. Its disk image now names the bundle "Grok Build.app",
    /// but the app still calls itself Cursor, so it's found by bundle ID.
    ///
    /// It honours `--user-data-dir`, and keeps its sign-in there: the cursorAuth tokens
    /// and the session's device key in globalStorage/state.vscdb, and other sign-ins
    /// (GitHub and the like) in that file's secret storage. Both are sealed with
    /// Electron's safeStorage, whose one key ("Cursor Safe Storage" in the keychain) all
    /// accounts share; what it seals stays in each account's folder. Each folder also
    /// gets its own instance lock and machine ID, so copies run side by side.
    ///
    /// The rest of ~/.cursor belongs to the Mac's user, so accounts share it:
    /// extensions, argv.json, plugins, the computer-use helper, AI code tracking, and the
    /// per-project folders in ~/.cursor/projects, where agent transcripts go. None of
    /// them holds the sign-in. A very long account name can push the folder's instance
    /// socket past macOS's 103-character limit, and Cursor then won't start.
    static let cursor = Provider(
        id: "cursor",
        name: "Cursor",
        bundleID: "com.todesktop.230313mzl4w4u92",
        linkSchemes: ["cursor"],
        download: URL(string: "https://cursor.com/download"),
        accounts: .separate(Separation(dataFolder: "Library/Application Support/Cursor", flag: "--user-data-dir"))
    )
}
