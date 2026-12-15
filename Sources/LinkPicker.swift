import SwiftUI

/// Asks which account a Claude link is for, when more than one could take it.
struct LinkPicker: View {
    @EnvironmentObject var model: Model
    let url: URL
    @State private var selection: Account.ID?

    private var targets: [Account] { Router.targets(in: model) }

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
                Button("Cancel") { model.pendingLink = nil }
                    .buttonStyle(PillButtonStyle(large: true))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 16)
        }
        .padding(22)
        .frame(width: 380)
        .background(Backdrop())
        .environment(\.colorScheme, .dark)
        .onAppear { selection = targets.first?.id }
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

    private func pick(_ account: Account) {
        Router.send(url, to: account, model: model)
        model.pendingLink = nil
    }
}
