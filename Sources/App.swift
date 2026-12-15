import SwiftUI

@main
struct AccountsForClaudeApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var model = Model()
    @AppStorage("onboarded") private var onboarded = false

    var body: some Scene {
        Window("Accounts for Claude Desktop", id: "main") {
            ContentView()
                .environmentObject(model)
                .onOpenURL { url in
                    if url.scheme == Launcher.scheme {
                        // A launcher handing over an account whose copy needs preparing.
                        let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                            .queryItems?.first { $0.name == "account" }?.value
                        if let name { model.open(named: name) }
                    } else if Router.schemes.contains(url.scheme ?? "") {
                        model.route(url)
                    }
                }
        }
        .handlesExternalEvents(matching: ["*"])
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appSettings) {
                Button("Setup Assistant…") { onboarded = false }
                    .disabled(!onboarded)
            }
            CommandGroup(replacing: .help) {
                Link("Accounts for Claude Desktop Help", destination: URL(string: "https://github.com/luigiplr/accounts-for-claude-desktop#readme")!)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
