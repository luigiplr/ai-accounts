import AppKit

/// The AI Accounts Dock icon's menu: every account, grouped by app, to open or
/// bring forward. A tick marks the open ones, as the Dock does for windows.
@MainActor
enum DockMenu {
    private static let target = Target()

    static func make(_ model: Model) -> NSMenu {
        model.refreshRunning()
        let menu = NSMenu()
        let providers = model.providersInUse
        for (i, provider) in providers.enumerated() {
            if providers.count > 1 {
                if i > 0 { menu.addItem(.separator()) }
                menu.addItem(.sectionHeader(title: provider.name))
            }
            for account in model.accounts where account.provider == provider {
                let item = NSMenuItem(title: account.title, action: #selector(Target.open(_:)), keyEquivalent: "")
                item.target = target
                item.representedObject = account.id
                item.state = model.isRunning(account) ? .on : .off
                menu.addItem(item)
            }
        }
        return menu
    }

    private final class Target: NSObject {
        @MainActor @objc func open(_ item: NSMenuItem) {
            guard let id = item.representedObject as? String, let model = Reach.model,
                  let account = model.accounts.first(where: { $0.id == id }) else { return }
            model.open(account)
        }
    }
}
