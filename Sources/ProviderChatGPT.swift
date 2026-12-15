import Foundation

extension Provider {
    /// ChatGPT for Mac: OpenAI's Electron app with ChatGPT and Codex in one, bundle
    /// ID com.openai.codex. Its sign-in lives in the Codex home folder (CODEX_HOME,
    /// usually ~/.codex), in auth.json, or in the keychain under a key made from that
    /// folder's path. Its window keeps its cookies and state in Electron's data
    /// folder, which CODEX_ELECTRON_USER_DATA_PATH and `--user-data-dir` set. OpenAI's
    /// own code opens a second copy this way, and a copy started like that comes up
    /// signed out beside the real one.
    ///
    /// So each account gets both: a data folder, and a Codex home inside it.
    ///
    /// A few things belong to the Mac's user rather than those folders, so accounts
    /// share them: its preferences (com.openai.codex), its logs, the downloaded Codex
    /// runtime in ~/.cache, the computer-use service and its Chrome extension host.
    /// None of them holds the sign-in. Two accounts can't sign in at the same moment,
    /// since the sign-in waits on one local port (1455).
    /// Checked with ChatGPT 26.1212.32238. The older native app (com.openai.chat) keeps
    /// one sign-in per Mac user and isn't supported.
    static let chatgpt = Provider(
        id: "chatgpt",
        name: "ChatGPT",
        bundleID: "com.openai.codex",
        linkSchemes: ["codex"],
        download: URL(string: "https://chatgpt.com/download"),
        accounts: .separate(Separation(
            dataFolder: "Library/Application Support/Codex",
            flag: "--user-data-dir",
            environment: { data in
                ["CODEX_ELECTRON_USER_DATA_PATH": data.path,
                 "CODEX_HOME": data.appending(path: codexHome, directoryHint: .isDirectory).path]
            },
            // Codex refuses a CODEX_HOME that doesn't exist yet.
            folders: [codexHome]
        ))
    )

    /// An account's Codex home, inside its data folder.
    private static let codexHome = "codex-home"
}
