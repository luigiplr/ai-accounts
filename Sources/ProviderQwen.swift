import Foundation

// Checked 2026-12-15 with Qwen 1.0.5 (build 1.0.5.164), the latest in its update feed
// (download.qwen.ai/macos/arm64/latest-mac.yml). qwen.ai/download still links 1.0.2.6, so
// the app came from the feed: https://download.qwen.ai/macos/arm64/Qwen-1.0.5.164.dmg,
// its SHA-512 matching the feed's.

extension Provider {
    /// Qwen, Alibaba's Qwen Chat app for Mac: Electron, not sandboxed, a window onto
    /// chat.qwen.ai. It honours Electron's `--user-data-dir` and keeps its sign-in there,
    /// as chat.qwen.ai's cookies and storage, along with its settings and MCP servers.
    /// Its single-instance lock lives in that folder too, so copies with different
    /// folders run side by side.
    ///
    /// Signing in through the browser ends with a qwen://open link that carries the
    /// token, and Qwen makes itself that link's handler each time it starts.
    static let qwen = Provider(
        id: "qwen",
        name: "Qwen",
        bundleID: "com.qwen.chat",
        linkSchemes: ["qwen"],
        download: URL(string: "https://qwen.ai/download"),
        accounts: .separate(Separation(dataFolder: "Library/Application Support/Qwen", flag: "--user-data-dir"))
    )
}
