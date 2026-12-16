import ServiceManagement
import SwiftUI

/// The ways to reach accounts besides the Dock and the menu bar (which get preview
/// cards of their own), as switches on one glass card: the quick switcher's shortcut
/// and opening at login. Shown on the
/// Dock page and in setup; the same settings as the Settings window.
struct ReachOptions: View {
    @AppStorage(Reach.Key.quickSwitcher) private var quickSwitcher = true
    @State private var atLogin = LoginItems.appOpensAtLogin

    var body: some View {
        VStack(spacing: 0) {
            row("command", "With a shortcut", "Type a name, press Return", isOn: $quickSwitcher) {
                Text(QuickSwitcher.shortcut.description)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.12)))
                    .opacity(quickSwitcher ? 1 : 0.45)
            }
            divider
            // Plainly: running in the background is what lets a sign-in from the
            // browser go back to the account that asked for it.
            row("power", "Open at login", "Keeps the menu bar ready, and browser sign-ins going to the right account",
                isOn: Binding(get: { atLogin }, set: { on in
                    LoginItems.setAppOpensAtLogin(on)
                    atLogin = LoginItems.appOpensAtLogin
                }))
        }
        .glass(radius: 14)
        .onChange(of: quickSwitcher) { QuickSwitcher.syncHotKey() }
        .onAppear { atLogin = LoginItems.appOpensAtLogin }
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 58)
    }

    private func row<Accessory: View>(_ symbol: String, _ title: String, _ detail: String, isOn: Binding<Bool>,
                                      @ViewBuilder accessory: () -> Accessory = { EmptyView() }) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.1)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 8)
            accessory()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Theme.teal)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}
