import SwiftUI

/// Asks which account a Claude link is for, when more than one could take it.
struct LinkPicker: View {
    @EnvironmentObject var model: Model
    let url: URL
    let finish: (Account?) -> Void
    @State private var selection: Account.ID?
    // Worked out once when the picker opens; reading it live in the body would
    // update the model mid-draw.
    @State private var targets: [Account] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Open link in…")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
            Text(url.host().map { "A Claude link for \($0)." } ?? "A Claude link.")
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)

            VStack(spacing: 6) {
                ForEach(Array(targets.enumerated()), id: \.element.id) { i, account in
                    row(account, index: i)
                }
            }
            .padding(.top, 16)

            HStack {
                Spacer()
                Button("Cancel") { finish(nil) }
                    .buttonStyle(PillButtonStyle(large: true))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 16)
        }
        .padding(22)
        .frame(width: 380)
        .background(Backdrop())
        .environment(\.colorScheme, .dark)
        .onAppear {
            targets = Router.targets(for: url, in: model)
            selection = targets.first?.id
        }
    }

    private func row(_ account: Account, index i: Int) -> some View {
        let open = model.isRunning(account)
        let shortcut: KeyboardShortcut? = i < 9 ? KeyboardShortcut(KeyEquivalent(Character(String(i + 1)))) : nil
        return Button { pick(account) } label: {
            HStack(spacing: 12) {
                Image(nsImage: account.icon).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 5) {
                        StatusDot(on: open)
                        Text(open ? "Open" : "Closed")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                Spacer()
                if i < 9 {
                    Text("⌘\(i + 1)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glass(radius: 12, highlighted: selection == account.id)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut)
        .onHover { if $0 { selection = account.id } }
    }

    private func pick(_ account: Account) { finish(account) }
}

/// The link picker in a small panel of its own, centred on the screen, so a
/// sign-in never brings up the whole app.
@MainActor
enum LinkPanel {
    static func ask(_ url: URL, model: Model) async -> Account? {
        await withCheckedContinuation { (done: CheckedContinuation<Account?, Never>) in
            let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            var answered = false
            let finish: (Account?) -> Void = { account in
                guard !answered else { return }
                answered = true
                panel.close()
                done.resume(returning: account)
            }
            let view = LinkPicker(url: url, finish: finish).environmentObject(model)
            panel.contentViewController = NSHostingController(rootView: view)
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.level = .floating
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
            panel.standardWindowButton(.zoomButton)?.isHidden = true
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { _ in
                MainActor.assumeIsolated { finish(nil) }
            }
            panel.center()
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        }
    }
}
