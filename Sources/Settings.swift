import ServiceManagement
import SwiftUI

/// The Settings window (⌘,): the ways to reach accounts from outside the app, on
/// the same dusk backdrop and glass cards as the main window.
struct SettingsView: View {
    @AppStorage(Reach.Key.menuBarIcon) private var menuBarIcon = true
    @AppStorage(Reach.Key.quickSwitcher) private var quickSwitcher = true
    @State private var atLogin = LoginItems.appOpensAtLogin
    @State private var needsApproval = LoginItems.needsApproval
    @State private var taken = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Settings")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)

            label("Show my accounts").padding(.top, 20)
            VStack(spacing: 0) {
                SettingRow(symbol: "menubar.rectangle", title: "In the menu bar", detail: "One click away", isOn: $menuBarIcon)
                SettingDivider()
                SettingRow(symbol: "command", title: "With a shortcut", detail: "Type a name, press Return", isOn: $quickSwitcher) {
                    ShortcutRecorder { refresh() }
                        .disabled(!quickSwitcher)
                        .opacity(quickSwitcher ? 1 : 0.45)
                }
            }
            .glass(radius: 14)
            .padding(.top, 8)
            if taken, quickSwitcher {
                note("Another app is using this shortcut.", color: Theme.clay).padding(.top, 8)
            }

            label("At login").padding(.top, 20)
            VStack(alignment: .leading, spacing: 0) {
                SettingRow(symbol: "power", title: "Open at login",
                           detail: "Keeps the menu bar ready, and browser sign-ins going to the right account",
                           isOn: Binding(get: { atLogin }, set: { on in
                               LoginItems.setAppOpensAtLogin(on)
                               refresh()
                           }))
                if needsApproval {
                    SettingDivider()
                    HStack {
                        Text("Waiting for your OK in System Settings.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer(minLength: 8)
                        Button("Allow…") { SMAppService.openSystemSettingsLoginItems() }
                            .buttonStyle(PillButtonStyle())
                    }
                    .padding(.leading, 58)
                    .padding(.trailing, 14)
                    .padding(.vertical, 10)
                }
            }
            .glass(radius: 14)
            .padding(.top, 8)
            note("Pick accounts to open with it in each account's ⋯ menu.").padding(.top, 10)
        }
        .padding(.horizontal, 24)
        .padding(.top, 44) // clear of the window's buttons
        .padding(.bottom, 24)
        .frame(width: 540, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Backdrop(quiet: true))
        .background(TransparentTitleBar())
        .environment(\.colorScheme, .dark)
        .onAppear(perform: refresh)
        .onChange(of: quickSwitcher) { refresh() }
    }

    /// A section's name, like the provider labels over the account list.
    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.white.opacity(0.65))
            .padding(.leading, 12)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String, color: Color = .white.opacity(0.5)) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(color)
            .padding(.leading, 12)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func refresh() {
        QuickSwitcher.syncHotKey()
        taken = QuickSwitcher.taken
        atLogin = LoginItems.appOpensAtLogin
        needsApproval = LoginItems.needsApproval
    }
}

/// Lets the backdrop run up under the title bar and hides the title, as the main
/// window does with `.hiddenTitleBar`, which a Settings scene can't take.
private struct TransparentTitleBar: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
        }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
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
                    .foregroundStyle(.white.opacity(recording ? 0.55 : 0.85))
                    .frame(minWidth: 88)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(.white.opacity(0.12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(recording ? Theme.teal : .white.opacity(0.18), lineWidth: recording ? 1.5 : 1)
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
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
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
