// Checked 2026-12-15 against Perplexity 26.48.0 (build 176), downloaded from
// https://www.perplexity.ai/personal-computer (https://macos-download.perplexity.ai/Perplexity.dmg).
// Its Sparkle feed (macos-download.perplexity.ai/appcast.xml) listed nothing newer that day.
import Foundation

extension Provider {
    /// Perplexity for Mac, the native Swift app that replaced the Mac App Store one in
    /// 2026 (ai.perplexity.macv3). It isn't sandboxed, but it keeps its sign-in in the
    /// keychain (its Authentication framework's KeychainCredentialStorage, in access
    /// groups under 7S8W4W365S.ai.perplexity), which every copy of the app shares, and
    /// it has no flag or environment variable that moves it. Perplexity remembers
    /// several accounts and switches between them itself, one at a time. It also
    /// registers a background agent (ai.perplexity.perplexityd), so it wasn't run here.
    static let perplexity = Provider(
        id: "perplexity",
        name: "Perplexity",
        bundleID: "ai.perplexity.macv3",
        download: URL(string: "https://www.perplexity.ai/personal-computer"),
        accounts: .unavailable(reason: "Keeps one sign-in per Mac user")
    )
}
