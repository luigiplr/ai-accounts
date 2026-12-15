import AppKit

/// Sends `claude://` links (sign-in callbacks, mostly) to the right account.
///
/// All the accounts run copies of one app with one bundle ID, so macOS would hand
/// a link to whichever copy it likes. This app registers as the handler instead,
/// and passes each link to the account it belongs to: straight away when only one
/// is open, otherwise after asking. Claude sets itself back as the handler each time
/// it starts, so the launchers and this app take it back (see `claim`).
enum Router {
    static let schemes = Provider.all.flatMap { $0.linkSchemes }

    /// Makes this app the handler for the providers' link schemes. Not for a demo
    /// in a throwaway home folder, which would take them from the real app.
    static func claim() {
        guard !Paths.isThrowawayHome else { return }
        let me = Bundle.main.bundleURL.standardizedFileURL
        for scheme in schemes {
            guard let probe = URL(string: "\(scheme)://"),
                  NSWorkspace.shared.urlForApplication(toOpen: probe)?.standardizedFileURL != me else { continue }
            NSWorkspace.shared.setDefaultApplication(at: me, toOpenURLsWithScheme: scheme) { _ in }
        }
    }

    /// Where a link can go: open accounts first, most recently opened first.
    @MainActor
    static func targets(for url: URL, in model: Model) -> [Account] {
        let accounts = model.accounts.filter { $0.provider.linkSchemes.contains(url.scheme ?? "") }
        let open = accounts
            .filter(model.isRunning)
            .sorted { (model.running[$0.dataKey]?.launchDate ?? .distantPast) > (model.running[$1.dataKey]?.launchDate ?? .distantPast) }
        return open + accounts.filter { !model.isRunning($0) }
    }

    /// Hands `url` to `account`, starting it first if it's closed.
    @MainActor
    static func send(_ url: URL, to account: Account, model: Model) async {
        model.refreshRunning()
        if let app = model.running[account.dataKey], let bundle = app.bundleURL {
            deliver(url, to: bundle)
            return
        }
        await model.openAndWait(account)
        // Wait for it to start, then deliver.
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(500))
            model.refreshRunning()
            if let app = model.running[account.dataKey], let bundle = app.bundleURL {
                try? await Task.sleep(for: .seconds(1)) // let Claude finish starting
                deliver(url, to: bundle)
                return
            }
        }
    }

    /// Opens the link with the copy of Claude at `bundle`. Launch Services tells
    /// running apps apart by their location, so it reaches that copy and no other.
    private static func deliver(_ url: URL, to bundle: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        NSWorkspace.shared.open([url], withApplicationAt: bundle, configuration: config)
    }

    /// The JavaScript a launcher runs after Claude starts, to take the links back.
    /// It does nothing when this app isn't installed.
    static var reclaimScript: String {
        let id = Bundle.main.bundleIdentifier ?? "io.github.luigiplr.ai-accounts"
        let schemes = Router.schemes.map { "\"\($0)\"" }.joined(separator: ",")
        return #"ObjC.import("AppKit");ObjC.import("CoreServices");if($.NSWorkspace.sharedWorkspace.URLForApplicationWithBundleIdentifier("\#(id)").js){[\#(schemes)].forEach(function(s){$.LSSetDefaultHandlerForURLScheme($(s),$("\#(id)"))})}"#
    }
}
