// Checked 2026-12-15 against Vibe 1.9.0 (build 1.9.0), the download on
// https://mistral.ai/products/vibe/ (https://storage.googleapis.com/mistralai-ci-desktop-app/vibe-1.9.0.dmg,
// signed by Mistral AI, 8FQF64XL6Y). Its update feed (latest-mac.yml there) listed nothing newer that day.
import Foundation

extension Provider {
    /// Vibe, Mistral's Electron app (formerly Le Chat, ai.mistral.lechat.desktop). It
    /// isn't sandboxed and has no keychain groups. Its sign-in lives in its data folder,
    /// ~/Library/Application Support/le-chat-desktop: tokens in its own store, sealed
    /// with Electron's safeStorage, beside the chat.mistral.ai cookies.
    ///
    /// The app picks that folder itself and ignores `--user-data-dir` (its packaged build
    /// overrides it, and the variable that moves it only works in development). It finds
    /// the folder through the Mac's own Application Support path, so CFFIXED_USER_HOME
    /// moves it: each account gets its data folder as that home, and the app keeps its
    /// data in Library/Application Support/le-chat-desktop inside it. HOME stays real, so
    /// the coding agent, its shell and ~/.vibe are the Mac user's own. `--user-data-dir`
    /// still goes on the command line, which is how a running account is told apart.
    /// Two copies started like this run side by side, signed out, each writing only to
    /// its own folder.
    ///
    /// Shared between accounts, since they belong to the Mac's user: ~/.vibe (the Vibe
    /// home the CLI also uses; Vibe tells its instances apart there), the log in
    /// ~/Library/Logs/le-chat-desktop, the app's preferences, and the "Vibe Safe Storage"
    /// keychain key. None of them holds the sign-in. The Mac's folders follow that home
    /// too, so an extra account saves downloads to Downloads inside its data folder.
    /// Vibe turns on Open at Login after sign-in, and a copy macOS opens at login doesn't
    /// get its account's folder, so it's best turned off in extra accounts.
    ///
    /// Vibe offers to move itself to /Applications when it runs from a folder without
    /// "Applications" in its path. The account copies live in ~/Applications, so it doesn't.
    static let mistral = Provider(
        id: "mistral",
        name: "Vibe",
        bundleID: "ai.mistral.lechat.desktop",
        linkSchemes: ["lechat"],
        download: URL(string: "https://mistral.ai/products/vibe/"),
        accounts: .separate(Separation(
            dataFolder: "Library/Application Support/le-chat-desktop",
            flag: "--user-data-dir",
            environment: { data in ["CFFIXED_USER_HOME": data.path] },
            // The account's home needs its Application Support folder before Vibe starts.
            folders: ["Library/Application Support"]
        ))
    )
}
