import Foundation

extension Provider {
    /// ChatGPT for Mac, a native app. It can't keep two accounts apart on one Mac:
    /// - It keeps its sign-in in the data-protection keychain, in the access group
    ///   2DC432GLL2.com.openai.shared. That keychain belongs to the macOS user, not to
    ///   a home folder, so every copy of the app reads the same sign-in.
    /// - It has no flag for another data folder, and its preferences and helper go to
    ///   the real home folder even when CFFIXED_USER_HOME points elsewhere.
    /// - A copy re-signed without OpenAI's provisioning profile is refused by the
    ///   keychain (errSecMissingEntitlement), so it can't stay signed in; one that
    ///   keeps OpenAI's entitlements is killed at launch.
    /// Checked with ChatGPT 1.2026.183. Its own account switcher swaps accounts in
    /// one window, one at a time.
    static let chatgpt = Provider(
        id: "chatgpt",
        name: "ChatGPT",
        bundleID: "com.openai.chat",
        accounts: .unavailable(reason: "ChatGPT keeps one sign-in per Mac user.")
    )
}
