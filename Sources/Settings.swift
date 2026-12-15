import ServiceManagement
import SwiftUI

/// The Settings window (⌘,): the ways to reach accounts from outside the app.
struct SettingsView: View {
    @AppStorage(Reach.Key.menuBarIcon) private var menuBarIcon = true
    @AppStorage(Reach.Key.quickSwitcher) private var quickSwitcher = true
    @State private var atLogin = LoginItems.appOpensAtLogin
    @State private var needsApproval = LoginItems.needsApproval
    @State private var taken = false

    var body: some View {
        Form {
            Section("Show my accounts") {
                Toggle("In the menu bar", isOn: $menuBarIcon)
                Toggle("With a shortcut", isOn: $quickSwitcher)
                LabeledContent("Shortcut") {
                    ShortcutRecorder { refresh() }
                }
                .disabled(!quickSwitcher)
                if taken, quickSwitcher {
                    Text("Another app is using this shortcut.")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            Section {
                Toggle("Open AI Accounts at login", isOn: Binding(get: { atLogin }, set: { on in
                    LoginItems.setAppOpensAtLogin(on)
                    refresh()
                }))
                if needsApproval {
                    Button("Allow in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
                }
            } footer: {
                Text("Pick accounts to open with it in each account's ⋯ menu.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: refresh)
        .onChange(of: quickSwitcher) { refresh() }
    }

    private func refresh() {
        QuickSwitcher.syncHotKey()
        taken = QuickSwitcher.taken
        atLogin = LoginItems.appOpensAtLogin
        needsApproval = LoginItems.needsApproval
    }
}

/// Shows the switcher's shortcut; click it, then press a new one. Escape keeps
/// the old one.
struct ShortcutRecorder: View {
    var changed: () -> Void = {}
    @State private var shortcut = QuickSwitcher.shortcut
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button(action: recording ? stop : start) {
                Text(recording ? "Type a shortcut" : shortcut.description)
                    .font(.system(size: 12.5, weight: recording ? .regular : .medium, design: .rounded))
                    .foregroundStyle(recording ? .secondary : .primary)
                    .frame(minWidth: 96)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(recording ? Color.accentColor : Color(nsColor: .separatorColor),
                                                  lineWidth: recording ? 2 : 1)
                            }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(recording ? "Recording shortcut" : "Shortcut, \(shortcut.description)")
            .accessibilityHint("Click, then press the new shortcut")
            if shortcut != .default, !recording {
                Button {
                    save(.default)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .help("Use ⌥Space")
                .accessibilityLabel("Reset to Option Space")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        QuickSwitcher.paused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stop()
            } else if let new = Shortcut(event: event) {
                save(new)
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            QuickSwitcher.paused = false
            changed()
        }
    }

    private func save(_ new: Shortcut) {
        shortcut = new
        QuickSwitcher.shortcut = new
        stop()
        changed()
    }
}
