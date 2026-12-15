import Foundation

// Checked 2026-12-15 with DeepSeek Harness 0.3.0-rc.2 (build commit 7196f87a), the latest
// in its stable update feed (download.deepseek.com/dsh-desk/feeds/mac-arm64/stable-mac.yml).
// Downloaded from https://download.deepseek.com/desktop/dsh-latest-macos-arm64.dmg,
// linked from deepseek.com/en/download. DeepSeek has no desktop chat app for Mac; this is it.

extension Provider {
    /// DeepSeek Harness, DeepSeek's agent app (Electron, not sandboxed), bundle ID
    /// com.deepseek.dsh. Its window keeps its cookies and settings in Electron's data
    /// folder, which `--user-data-dir` sets. Its sign-in (a DeepSeek account or an API
    /// key, in .credentials.yaml), sessions and runtime live in the harness home, ~/.dsh
    /// normally, which DSH_HOME moves. The app allows one window per harness home.
    ///
    /// So each account gets both: a data folder, and a harness home inside it. Signing in
    /// comes back to a local server each copy runs on its own port, not a link.
    ///
    /// The default workspace (~/Documents/deepseek-harness) and the logs belong to the
    /// Mac's user, so accounts share them. Neither holds the sign-in.
    static let deepseek = Provider(
        id: "deepseek",
        name: "DeepSeek Harness",
        bundleID: "com.deepseek.dsh",
        linkSchemes: ["dsh"],
        download: URL(string: "https://www.deepseek.com/en/download/"),
        accounts: .separate(Separation(
            dataFolder: "Library/Application Support/@deepseek-ai/dsh-desktop",
            flag: "--user-data-dir",
            environment: { data in
                ["DSH_HOME": data.appending(path: "dsh-home", directoryHint: .isDirectory).path]
            }
        ))
    )
}
