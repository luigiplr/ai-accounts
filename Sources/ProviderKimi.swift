import Foundation

extension Provider {
    /// Kimi for Mac, Moonshot AI's Electron app. It honours Electron's
    /// `--user-data-dir`, and keeps its sign-in there: the kimi.ai cookies and local
    /// storage, and its own token store (bridge-store/token-store.json, sealed with
    /// Electron's safeStorage). Copies with different folders run side by side.
    ///
    /// A few of its extras belong to the Mac's user rather than the data folder, so
    /// accounts share them: the browser bridge (~/.kimi-webbridge, one daemon on
    /// 127.0.0.1:10086), the tools in ~/.kimi-work, the computer-use service and the
    /// log in ~/Library/Logs/kimi-desktop. None of them holds the sign-in.
    /// Checked with Kimi 3.2.33.
    static let kimi = Provider(
        id: "kimi",
        name: "Kimi",
        bundleID: "com.moonshot.kimichat",
        linkSchemes: ["kimi", "kimi-work"],
        download: URL(string: "https://www.kimi.com/en/products/download"),
        accounts: .separate(Separation(dataFolder: "Library/Application Support/kimi-desktop", flag: "--user-data-dir"))
    )
}
