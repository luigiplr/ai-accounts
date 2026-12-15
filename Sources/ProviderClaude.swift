import Foundation

extension Provider {
    /// Claude Desktop, an Electron app. Its signed build ignores CLAUDE_USER_DATA_DIR
    /// but honours Electron's `--user-data-dir`, which keeps each account's sign-in,
    /// chats and settings in a folder of its own.
    static let claude = Provider(
        id: "claude",
        name: "Claude",
        bundleID: "com.anthropic.claudefordesktop",
        linkSchemes: ["claude", "msauth.com.anthropic.claudefordesktop"],
        download: URL(string: "https://claude.ai/download"),
        accounts: .separate(Separation(dataFolder: "Library/Application Support/Claude", flag: "--user-data-dir"))
    )
}
