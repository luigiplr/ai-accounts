import SwiftUI

/// The first-run walkthrough: what the app does, what it needs, the Dock, and a
/// first account. Shown again from the app menu's "Setup Assistant…".
struct OnboardingView: View {
    @EnvironmentObject var model: Model
    @Environment(\.colorScheme) private var scheme
    let finish: () -> Void

    // `-OnboardingStartPage n` at launch opens page n, for screenshots.
    @State private var page = UserDefaults.standard.integer(forKey: "OnboardingStartPage")
    @State private var appManagement: AppManagement.State = .unknown
    @State private var dockApps = true
    @State private var dockFolder = true
    @State private var adding = false
    @State private var countBeforeAdding = 0

    private let pages = 4

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch page {
                case 0: welcome
                case 1: requirements
                case 2: dock
                default: firstAccount
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 40)
            .padding(.top, 28)
            .id(page)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))

            Divider()
            footer
        }
        .frame(width: 520, height: 470)
        .sheet(isPresented: $adding, onDismiss: {
            if model.accounts.count > countBeforeAdding { finish() }
        }) { LogoSheet(account: nil) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from System Settings: check again.
            if page == 1, appManagement == .blocked { recheck() }
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
            VStack(spacing: 8) {
                Text("Several Claude accounts, side by side")
                    .font(.title2.weight(.semibold))
                Text("Each account gets its own Claude, signed in on its own.")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 14) {
                feature("person.2", "Separate sign-ins", "Chats, settings and connectors stay with their account.")
                feature("app.badge", "A logo on each icon", "Tell them apart in the Dock, even while they're open.")
                feature("macwindow.on.rectangle", "Open together", "Switch between accounts without signing out.")
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
    }

    private var requirements: some View {
        VStack(alignment: .leading, spacing: 18) {
            header("Before you start", "Two quick checks.")
            VStack(spacing: 0) {
                checkRow(
                    symbol: "checkmark.seal",
                    title: "Claude Desktop",
                    detail: model.claudeInstalled ? "Found in Applications." : "This app opens Claude Desktop, so it needs to be installed.",
                    state: model.claudeInstalled ? .done : .action
                ) {
                    if !model.claudeInstalled {
                        HStack {
                            Link("Get Claude", destination: URL(string: "https://claude.ai/download")!)
                            Button("Check Again") { model.load(); if model.claudeInstalled { recheck() } }
                        }
                    }
                }
                Divider().padding(.leading, 44)
                checkRow(
                    symbol: "app.badge.checkmark",
                    title: "App Management",
                    detail: appManagementDetail,
                    state: appManagement == .allowed ? .done : appManagement == .checking ? .busy : appManagement == .blocked ? .action : .idle
                ) {
                    switch appManagement {
                    case .blocked:
                        Button("Open System Settings") { NSWorkspace.shared.open(AppManagement.settingsURL) }
                    case .unknown:
                        Button("Check") { recheck() }.disabled(!model.claudeInstalled)
                    default:
                        EmptyView()
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.background.secondary))
            Text("This app only changes its own copies of Claude. The Claude in Applications is never touched.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .onAppear { if appManagement == .unknown, model.claudeInstalled { recheck() } }
    }

    private var appManagementDetail: String {
        switch appManagement {
        case .allowed: "Allowed. Logos show on running Dock icons."
        case .checking: "Checking…"
        case .blocked: "Turn on Accounts for Claude Desktop, then come back. Without it, running accounts show the plain Claude icon."
        case .unknown: "Lets each account's logo show on its Dock icon while it's open."
        }
    }

    private var dock: some View {
        VStack(alignment: .leading, spacing: 18) {
            header("Your Dock", "You can change these later.")
            VStack(spacing: 0) {
                toggleRow("dock.rectangle", "Keep accounts in the Dock", "One icon per account, on the left.", $dockApps)
                Divider().padding(.leading, 44)
                toggleRow("folder", "Folder next to Downloads", "All your accounts in one stack.", $dockFolder)
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.background.secondary))
            Text("The Dock restarts for a moment when it changes.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private var firstAccount: some View {
        VStack(spacing: 20) {
            HStack(spacing: -14) {
                ForEach(model.accounts.prefix(3)) { a in
                    Image(nsImage: a.icon).resizable().frame(width: 72, height: 72)
                }
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 58, height: 58)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .padding(.leading, 24)
            }
            .padding(.top, 12)
            VStack(spacing: 8) {
                Text(model.accounts.count > 1 ? "Add an account" : "Add your first account")
                    .font(.title2.weight(.semibold))
                Text(model.accounts.count > 1
                     ? "Your existing accounts are already here. Add another, or start using them."
                     : "Personal is your current Claude sign-in. Add one for work, a client, or anything else.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                countBeforeAdding = model.accounts.count
                adding = true
            } label: {
                Label("Add Account", systemImage: "plus").padding(.horizontal, 8)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            Text("Sign in to each new account with your other Claude windows closed.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            HStack(spacing: 7) {
                ForEach(0..<pages, id: \.self) { i in
                    Circle()
                        .fill(i == page ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(page + 1) of \(pages)")
            Spacer()
            if page > 0 {
                Button("Back") { go(page - 1) }
            }
            Button(primaryTitle, action: next)
                .keyboardShortcut(.defaultAction)
                .disabled(page == 1 && !model.claudeInstalled)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var primaryTitle: String {
        switch page {
        case 0: "Get Started"
        case 1: appManagement == .blocked ? "Skip for Now" : "Continue"
        case 2: "Continue"
        default: "Done"
        }
    }

    private func next() {
        switch page {
        case 2:
            if dockApps != model.inDock { model.setInDock(dockApps) }
            if dockFolder != model.folderInDock { model.setFolderInDock(dockFolder) }
            go(3)
        case 3:
            finish()
        default:
            go(page + 1)
        }
    }

    private func go(_ p: Int) {
        withAnimation(.snappy(duration: 0.3)) { page = p }
    }

    private func recheck() {
        appManagement = .checking
        Task { appManagement = await AppManagement.check() }
    }

    // MARK: Pieces

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.weight(.semibold))
            Text(subtitle).foregroundStyle(.secondary)
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
        }
    }

    private enum RowState { case idle, busy, done, action }

    private func checkRow<Trailing: View>(symbol: String, title: String, detail: String, state: RowState,
                                          @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            switch state {
            case .done: Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green)
            case .busy: ProgressView().controlSize(.small)
            default: trailing()
            }
        }
        .padding(12)
        .frame(minHeight: 64)
    }

    private func toggleRow(_ symbol: String, _ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(title, isOn: on).labelsHidden().toggleStyle(.switch)
        }
        .padding(12)
        .frame(minHeight: 60)
    }
}
