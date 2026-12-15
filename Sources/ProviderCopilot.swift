// Checked 2026-12-15 against Copilot 159.0.4402.55 (build 159.0.4402.55), from Microsoft's
// installer at https://www.microsoft.com/en-us/copilot/download-copilot-app
// (go.microsoft.com/fwlink/?LinkId=2325114, Copilot-159.0.4402.55.pkg), read without installing.
import Foundation

extension Provider {
    /// Microsoft Copilot for Mac (com.microsoft.m365copilot): Microsoft's own installer
    /// now ships it, built on the Edge framework, and it replaces the Mac App Store app
    /// (com.microsoft.copilot-mac). It isn't sandboxed, but its Microsoft sign-in goes
    /// through OneAuth into the keychain group UBF8T346G9.com.microsoft.identity.universalstorage,
    /// which every copy of the app (and Microsoft's other apps) shares, by way of
    /// CopilotAppHost, a login item that runs once per Mac user. Nothing moves either.
    /// The installer needs an administrator and adds Microsoft's updater, so it wasn't
    /// installed or run here.
    static let copilot = Provider(
        id: "copilot",
        name: "Copilot",
        bundleID: "com.microsoft.m365copilot",
        download: URL(string: "https://www.microsoft.com/en-us/copilot/download-copilot-app"),
        accounts: .unavailable(reason: "Keeps one sign-in per Mac user")
    )
}
