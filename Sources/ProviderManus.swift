import Foundation

// Checked 2026-12-15 with Manus Studio 2.1.13 (build 2.1.13.91), the latest in its update
// feed (download.manus.im/latest-mac.yml). manus.im/desktop still links 2.1.11, so the app
// came from the feed: https://download.manus.im/Manus-Setup-2.1.13.dmg, its SHA-512
// matching the feed's.

extension Provider {
    /// Manus Studio, the Manus desktop app (Electron, not sandboxed), bundle ID
    /// im.manus.desktop. Its release build sets its data folder itself, always
    /// ~/Library/Application Support/Manus, and ignores `--user-data-dir`; the variable that
    /// moves it works only in Manus's own development builds. Its single-instance lock
    /// lives in that folder, so a second copy quits at once. Two copies started with
    /// different folders wrote nothing to either and shared the one folder, so accounts
    /// can't be kept apart.
    static let manus = Provider(
        id: "manus",
        name: "Manus Studio",
        bundleID: "im.manus.desktop",
        download: URL(string: "https://manus.im/desktop"),
        accounts: .unavailable(reason: "Manus Studio keeps every account in one folder.")
    )
}
