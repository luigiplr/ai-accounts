// Checked 2026-12-15 against Gemini 1.156.8.1774 (build 1.156.8.1774), downloaded from
// https://gemini.google/mac (https://dl.google.com/release2/j33ro/release/Gemini.dmg).
// That link serves Google's current release; its updater (Keystone) wasn't queried.
import Foundation

extension Provider {
    /// Gemini for Mac, Google's native Swift app (com.google.GeminiMacOS, Apple silicon,
    /// macOS 15 or later). It isn't sandboxed, but its Google sign-in lives in the
    /// keychain, in the access group EQHXZ8M8AV.com.google.GeminiMacOS that every copy
    /// of the app shares, and it has no flag or environment variable that moves it.
    /// Gemini switches between Google accounts itself (Add account, Switch account),
    /// one at a time. It also registers a login item, a launch daemon
    /// (com.google.gemini.backupmanager) and Google's updater, so it wasn't run here.
    static let gemini = Provider(
        id: "gemini",
        name: "Gemini",
        bundleID: "com.google.GeminiMacOS",
        download: URL(string: "https://gemini.google/mac"),
        accounts: .unavailable(reason: "Keeps one sign-in per Mac user")
    )
}
