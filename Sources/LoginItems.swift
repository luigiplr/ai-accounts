import AppKit
import ServiceManagement
import SwiftUI

/// Opening at login: AI Accounts itself (a login item, through SMAppService), and
/// the accounts chosen in their ⋯ menus, which it opens before going to the
/// background.
@MainActor
enum LoginItems {
    private static let accountsKey = "openAtLogin"
    /// Stands in for the real login item in a throwaway home, which mustn't
    /// register one for the Mac's user.
    private static let demoKey = "demoOpensAtLogin"

    static var appOpensAtLogin: Bool {
        Paths.isThrowawayHome ? UserDefaults.standard.bool(forKey: demoKey) : SMAppService.mainApp.status == .enabled
    }

    /// True when macOS wants the login item allowed in System Settings first.
    static var needsApproval: Bool {
        !Paths.isThrowawayHome && SMAppService.mainApp.status == .requiresApproval
    }

    static func setAppOpensAtLogin(_ on: Bool) {
        if Paths.isThrowawayHome {
            UserDefaults.standard.set(on, forKey: demoKey)
            return
        }
        let status = SMAppService.mainApp.status
        if !on, status == .notRegistered || status == .notFound { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Reach.model?.error = error.localizedDescription
        }
    }

    private static var accountIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: accountsKey) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: accountsKey) }
    }

    static func opensAtLogin(_ account: Account) -> Bool { accountIDs.contains(account.id) }

    /// Choosing an account to open at login has AI Accounts open at login too,
    /// since it's what opens the account.
    static func setOpensAtLogin(_ account: Account, _ on: Bool) {
        if on { accountIDs.insert(account.id) } else { accountIDs.remove(account.id) }
        if on, !appOpensAtLogin { setAppOpensAtLogin(true) }
    }

    /// True when macOS started the app as a login item. `-LaunchedAtLogin YES`
    /// pretends it did (for a demo in a throwaway home).
    static var launchedAtLogin: Bool {
        if UserDefaults.standard.bool(forKey: "LaunchedAtLogin") { return true }
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// Opens the accounts chosen for login, one after another.
    static func openAccounts(_ model: Model) async {
        let ids = accountIDs
        for account in model.accounts where ids.contains(account.id) {
            await model.openAndWait(account)
        }
    }
}

/// "Open at Login", for an account's ⋯ menu.
struct OpenAtLoginToggle: View {
    let account: Account
    @State private var on = false

    var body: some View {
        Toggle("Open at Login", isOn: Binding(get: { on }, set: { value in
            on = value
            LoginItems.setOpensAtLogin(account, value)
        }))
        .onAppear { on = LoginItems.opensAtLogin(account) }
    }
}
