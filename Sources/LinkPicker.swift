import SwiftUI

/// Asks which account a sign-in link is for, when more than one could take it.
/// The arrow keys move the selection, Return opens it, ⌘1–9 pick directly.
struct LinkPicker: View {
    @EnvironmentObject var model: Model
    let url: URL
    let finish: (Account?) -> Void
    @State private var selection: Account.ID?
    @FocusState private var focused: Bool
    // Worked out once when the picker opens; reading it live in the body would
    // update the model mid-draw.
    @State private var targets: [Account] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Open link in…")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
            Text(linkDescription)
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)

            VStack(spacing: 6) {
                ForEach(Array(targets.enumerated()), id: \.element.id) { i, account in
                    row(account, index: i)
                }
            }
            .padding(.top, 16)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { finish(nil) }
                    .buttonStyle(PillButtonStyle(large: true))
                    .keyboardShortcut(.cancelAction)
                Button("Open") { if let picked = targets.first(where: { $0.id == selection }) { finish(picked) } }
                    .buttonStyle(PillButtonStyle(prominent: true, large: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)
            }
            .padding(.top, 18)
        }
        .padding(.horizontal, 22)
        .padding(.top, 30)
        .padding(.bottom, 22)
        .frame(width: 380)
        .background(Backdrop(quiet: true))
        .environment(\.colorScheme, .dark)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onAppear {
            targets = Router.targets(for: url, in: model)
            selection = targets.first?.id
            focused = true
        }
    }

    private var linkDescription: String {
        let app = Provider.handling(scheme: url.scheme)?.name ?? "sign-in"
        return url.host().map { "A \(app) link for \($0)." } ?? "A \(app) link."
    }

    private func move(_ step: Int) {
        guard !targets.isEmpty else { return }
        let i = targets.firstIndex { $0.id == selection } ?? -step
        selection = targets[min(max(i + step, 0), targets.count - 1)].id
    }

    private func row(_ account: Account, index i: Int) -> some View {
        let open = model.isRunning(account)
        let shortcut: KeyboardShortcut? = i < 9 ? KeyboardShortcut(KeyEquivalent(Character(String(i + 1)))) : nil
        return Button { pick(account) } label: {
            HStack(spacing: 12) {
                Image(nsImage: account.icon).resizable().interpolation(.high).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.title)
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
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(selection == account.id ? 0.45 : 0), lineWidth: 1)
            }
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
            // Cancel and Esc close it; a lone close button would only look stray.
            panel.standardWindowButton(.closeButton)?.isHidden = true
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
