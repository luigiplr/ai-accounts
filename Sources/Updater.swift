import AppKit
import Security

/// Keeps the app up to date from the project's GitHub releases.
///
/// Not Sparkle: Sparkle wants its own EdDSA key to sign every update, which would be one
/// more secret for the release lane to hold. Every release here is already signed with
/// the Developer ID and notarized by Apple, so an update is trusted the way macOS trusts
/// the app itself: its code signature must be valid and come from the same team, for the
/// same bundle ID. Builds without that signature (from source) never update themselves.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable { case idle, downloading, ready(version: String), installing, failed }
    @Published private(set) var state: State = .idle

    private static let latest = URL(string: "https://api.github.com/repos/luigiplr/accounts-for-claude-desktop/releases/latest")!
    private static let asset = "accounts-for-claude-desktop-mac.zip"
    private static let team = "N7TM93NL4Q"
    private var staged: URL?
    private var lastCheck = Date.distantPast

    private var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    private var bundleID: String { Bundle.main.bundleIdentifier ?? "" }

    /// Checks at most every few hours; downloads and verifies a newer release in the background.
    func check(force: Bool = false) {
        guard state == .idle || state == .failed, Self.isSignedByUs(Bundle.main.bundleURL, bundleID: bundleID) else { return }
        guard force || Date().timeIntervalSince(lastCheck) > 4 * 3600 else { return }
        lastCheck = Date()
        Task { await run() }
    }

    private func run() async {
        do {
            var req = URLRequest(url: Self.latest, timeoutInterval: 15)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let release = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = release["tag_name"] as? String,
                  let assets = release["assets"] as? [[String: Any]],
                  let link = assets.first(where: { $0["name"] as? String == Self.asset })?["browser_download_url"] as? String,
                  let url = URL(string: link) else { return }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            guard version.compare(current, options: .numeric) == .orderedDescending else { return }

            state = .downloading
            let (zip, _) = try await URLSession.shared.download(from: url)
            let dir = FileManager.default.temporaryDirectory.appending(path: "accounts-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", zip.path, dir.path]
            try unzip.run()
            unzip.waitUntilExit()
            guard unzip.terminationStatus == 0,
                  let app = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                    .first(where: { $0.pathExtension == "app" }),
                  Self.isSignedByUs(app, bundleID: bundleID) else {
                state = .failed
                return
            }
            staged = app
            state = .ready(version: version)
        } catch {
            state = .failed
        }
    }

    /// Swaps the new version in and relaunches. The old one goes to the Trash.
    func installAndRelaunch() {
        guard let staged, case .ready = state else { return }
        state = .installing
        let current = Bundle.main.bundleURL
        do {
            _ = try FileManager.default.replaceItemAt(current, withItemAt: staged, backupItemName: nil, options: [])
        } catch {
            state = .failed
            return
        }
        // Reopen once this process has quit.
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", current.path]
        try? relaunch.run()
        NSApp.terminate(nil)
    }

    /// True when `app` has a valid signature from this project's Developer ID, for this app.
    static func isSignedByUs(_ app: URL, bundleID: String) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\" and identifier \"\(bundleID)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }
}
