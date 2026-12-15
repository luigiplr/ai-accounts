import SwiftUI

/// The first-run walkthrough: what the app does, what it needs, the Dock, and a
/// first account. Shown again from the app menu's "Setup Assistant…".
struct OnboardingView: View {
    @EnvironmentObject var model: Model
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
        HStack(spacing: 0) {
            hero
                .frame(width: 360)
                .id("hero\(page)")
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    switch page {
                    case 0: welcome
                    case 1: requirements
                    case 2: dock
                    default: firstAccount
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                footer
            }
            .padding(.trailing, 40)
            .padding(.top, 64)
            .padding(.bottom, 28)
        }
        .sheet(isPresented: $adding, onDismiss: {
            if model.accounts.count > countBeforeAdding { finish() }
        }) { LogoSheet(account: nil) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from System Settings: check again.
            if page == 1, appManagement == .blocked { recheck() }
        }
    }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        switch page {
        case 0: HeroStack(icons: [NSApp.applicationIconImage], size: 170)
        case 1: Orb(symbol: appManagement == .allowed ? "checkmark.shield" : "shield.lefthalf.filled", tint: Theme.teal)
        case 2: Orb(symbol: "dock.rectangle", tint: Color(red: 0.45, green: 0.50, blue: 0.95))
        default: HeroStack(icons: model.accounts.map(\.icon), size: 140, trailingPlus: true)
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Claude accounts, side by side")
            subtitle("Each account gets its own Claude, signed in on its own.")
            VStack(alignment: .leading, spacing: 16) {
                feature("person.2.fill", "Separate sign-ins", "Chats, settings and connectors stay with their account.")
                feature("app.badge.fill", "A logo on each icon", "Tell them apart in the Dock, even while they're open.")
                feature("macwindow.on.rectangle", "Open together", "Switch accounts without signing out.")
            }
            .padding(.top, 28)
        }
    }

    private var requirements: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Before you start")
            subtitle("Two quick checks.")
            VStack(spacing: 10) {
                checkRow(
                    symbol: "shippingbox.fill",
                    title: "Claude Desktop",
                    detail: model.claudeInstalled ? "Found in Applications." : "This app opens Claude Desktop, so install it first.",
                    state: model.claudeInstalled ? .done : .action
                ) {
                    HStack(spacing: 6) {
                        Link("Get Claude", destination: URL(string: "https://claude.ai/download")!)
                            .buttonStyle(PillButtonStyle())
                        Button("Check") { model.load(); if model.claudeInstalled { recheck() } }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                checkRow(
                    symbol: "lock.shield.fill",
                    title: "App Management",
                    detail: appManagementDetail,
                    state: appManagement == .allowed ? .done : appManagement == .checking ? .busy : .action
                ) {
                    switch appManagement {
                    case .blocked:
                        Button("Open Settings") { NSWorkspace.shared.open(AppManagement.settingsURL) }
                            .buttonStyle(PillButtonStyle(prominent: true))
                    default:
                        Button("Check") { recheck() }
                            .buttonStyle(PillButtonStyle())
                            .disabled(!model.claudeInstalled)
                    }
                }
            }
            .padding(.top, 26)
            note("This app only changes its own copies of Claude. The Claude in Applications is never touched.")
        }
        .onAppear { if appManagement == .unknown, model.claudeInstalled { recheck() } }
    }

    private var appManagementDetail: String {
        switch appManagement {
        case .allowed: "Allowed. Logos show on open accounts in the Dock."
        case .checking: "Checking…"
        case .blocked: "Turn on Accounts for Claude Desktop, then come back. Without it, open accounts show the plain Claude icon."
        case .unknown: "Lets each account's logo show in the Dock while it's open."
        }
    }

    private var dock: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Your Dock")
            subtitle("You can change these later.")
            VStack(spacing: 10) {
                toggleRow("square.grid.3x1.below.line.grid.1x2", "Keep accounts in the Dock", "One icon per account, on the left.", $dockApps)
                toggleRow("folder.fill", "Folder by Downloads", "All your accounts in one stack.", $dockFolder)
            }
            .padding(.top, 26)
            note("The Dock restarts for a moment when it changes.")
        }
    }

    private var firstAccount: some View {
        VStack(alignment: .leading, spacing: 0) {
            title(model.accounts.count > 1 ? "Add an account" : "Add your first account")
            subtitle(model.accounts.count > 1
                     ? "Your existing accounts are already set up. Add another, or start using them."
                     : "Personal is your current Claude sign-in. Add one for work, a client, or anything else.")
            Button {
                countBeforeAdding = model.accounts.count
                adding = true
            } label: {
                Label("Add Account", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle(prominent: true, large: true))
            .padding(.top, 28)
            note("Sign in to each new account with your other Claude windows closed.")
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<pages, id: \.self) { i in
                    Capsule()
                        .fill(.white.opacity(i == page ? 0.9 : 0.25))
                        .frame(width: i == page ? 18 : 6, height: 6)
                }
            }
            .animation(.snappy, value: page)
            .accessibilityElement()
            .accessibilityLabel("Step \(page + 1) of \(pages)")
            Spacer()
            if page > 0 {
                Button("Back") { go(page - 1) }
                    .buttonStyle(PillButtonStyle(large: true))
            }
            Button(primaryTitle, action: next)
                .buttonStyle(PillButtonStyle(prominent: true, large: true))
                .keyboardShortcut(.defaultAction)
                .disabled(page == 1 && !model.claudeInstalled)
        }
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
        withAnimation(.snappy(duration: 0.35)) { page = p }
    }

    private func recheck() {
        appManagement = .checking
        Task {
            let result = await AppManagement.check()
            withAnimation(.snappy) { appManagement = result }
        }
    }

    // MARK: Pieces

    private func title(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func subtitle(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.65))
            .padding(.top, 8)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.5))
            .padding(.top, 16)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .glass(radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private enum RowState { case busy, done, action }

    private func checkRow<Trailing: View>(symbol: String, title: String, detail: String, state: RowState,
                                          @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 34, height: 34)
                .glass(radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            switch state {
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.teal)
                    .shadow(color: Theme.teal.opacity(0.6), radius: 6)
                    .transition(.scale.combined(with: .opacity))
            case .busy: ProgressView().controlSize(.small)
            case .action: trailing()
            }
        }
        .padding(12)
        .glass()
    }

    private func toggleRow(_ symbol: String, _ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 34, height: 34)
                .glass(radius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Toggle(title, isOn: on).labelsHidden().toggleStyle(.switch).tint(Theme.teal)
        }
        .padding(12)
        .glass()
    }
}
