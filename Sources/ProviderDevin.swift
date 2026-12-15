import Foundation

// Checked 2026-12-15 with Devin 3.17.21 (VS Code 1.141.2, commit 9dee895f), the latest:
// its update feed (windsurf-stable.codeium.com/api/update) offers nothing newer.
// Downloaded from https://windsurf-stable.codeiumdata.com/darwin-arm64-dmg/stable/9dee895f488dfc2c5828f933784b48cf246316a5-b75b17258767d2e640ed816ed67d2ef4/Devin-darwin-arm64-3.17.21.dmg,
// which windsurf.com/download (now devin.ai/download) points to; its SHA-256 matched the feed's.

extension Provider {
    /// Devin, the new name for Windsurf: Cognition's VS Code fork (Electron, not
    /// sandboxed), still bundle ID com.exafunction.windsurf. It honours
    /// `--user-data-dir`, and keeps its own sign-in there, in globalStorage/state.vscdb's
    /// secret storage, sealed with Electron's safeStorage. The key ("Devin Safe Storage" in
    /// the keychain) is shared; the sealed sessions stay in each account's folder. Each
    /// folder gets its own instance lock, so copies run side by side, and a copy given a
    /// folder skips Devin's one-time move of Windsurf's old data.
    ///
    /// Its agent runs as a separate `devin acp` process that keeps its chats in one store
    /// for the Mac's user (~/.local/share/devin). DEVIN_SESSIONS_DIR moves that store, so
    /// each account gets its own inside its data folder.
    ///
    /// Some things belong to the Mac's user, so accounts share them: the GitHub sign-in
    /// (Devin keeps it in ~/.devin-shared on purpose, for every folder), workspace trust,
    /// extensions and argv.json in ~/.devin, ~/.codeium/windsurf (MCP config, rules), and
    /// the agent's settings and MCP sign-ins in ~/.config/devin and ~/.local/share/devin.
    /// Devin's own sign-in isn't among them.
    static let devin = Provider(
        id: "devin",
        name: "Devin",
        bundleID: "com.exafunction.windsurf",
        linkSchemes: ["devin", "windsurf"],
        download: URL(string: "https://devin.ai/download"),
        accounts: .separate(Separation(
            dataFolder: "Library/Application Support/Devin",
            flag: "--user-data-dir",
            environment: { data in
                ["DEVIN_SESSIONS_DIR": data.appending(path: "devin-sessions", directoryHint: .isDirectory).path]
            }
        ))
    )
}
