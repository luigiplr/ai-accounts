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
            SettingRow(symbol: "power", title: "Open at login", detail: "Keeps the menu bar ready, and browser sign-ins going to the right account",
                isOn: Binding(get: { atLogin }, set: { on in
                    LoginItems.setAppOpensAtLogin(on)
                    atLogin = LoginItems.appOpensAtLogin
                }))
        }
        .glass(radius: 14)
        .onChange(of: quickSwitcher) { QuickSwitcher.syncHotKey() }
        .onAppear { atLogin = LoginItems.appOpensAtLogin }
    }

    private var divider: some View { SettingDivider() }

    private func row<Accessory: View>(_ symbol: String, _ title: String, _ detail: String, isOn: Binding<Bool>,
                                      @ViewBuilder accessory: @escaping () -> Accessory) -> some View {
        SettingRow(symbol: symbol, title: title, detail: detail, isOn: isOn, accessory: accessory)
    }
}

/// One switch on a glass card: a symbol in a tile, a title over a line of detail,
/// anything extra, then the switch. Shared by the Dock page, setup and Settings.
struct SettingRow<Accessory: View>: View {
    let symbol: String
    let title: String
    let detail: String
    @Binding var isOn: Bool
    @ViewBuilder var accessory: () -> Accessory

    init(symbol: String, title: String, detail: String, isOn: Binding<Bool>,
         @ViewBuilder accessory: @escaping () -> Accessory) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        _isOn = isOn
        self.accessory = accessory
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.1)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
            Toggle(title, isOn: $isOn)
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

extension SettingRow where Accessory == EmptyView {
    init(symbol: String, title: String, detail: String, isOn: Binding<Bool>) {
        self.init(symbol: symbol, title: title, detail: detail, isOn: isOn) { EmptyView() }
    }
}

/// The hairline between `SettingRow`s, starting after the symbol tiles.
struct SettingDivider: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 58)
    }
}
