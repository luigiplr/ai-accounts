import SwiftUI

/// The first-run walkthrough: what the app does, what it needs, the accounts, and
/// then the Dock, which shows the accounts just added. Shown again from the app
/// menu's "Setup Assistant…".
struct OnboardingView: View {
    @EnvironmentObject var model: Model
    let finish: () -> Void

    // `-OnboardingStartPage n` at launch opens page n, for screenshots.
    @State private var page = UserDefaults.standard.integer(forKey: "OnboardingStartPage")
    @State private var appManagement: AppManagement.State = .unknown
    @State private var openedSettings = false
    @State private var editing: Account?
    @State private var dockApps = true
    @AppStorage(Reach.Key.menuBarIcon) private var menuBarIcon = true
    @State private var dockFolder = true
    @State private var adding = false
    @State private var countBeforeAdding = 0
    @State private var addingFor: Provider?

    private let pages = 4

    var body: some View {
        // One centred composition: the hero, then a column of fixed width holding the
        // page and its footer, so the text, the dots and the buttons share its edges.
        HStack(spacing: 48) {
            hero
                .frame(width: 340)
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
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.bottom, 24)
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                footer
            }
            .frame(maxWidth: 560)
            .padding(.top, 64)
            .padding(.bottom, 32)
        }
        // The Dock is the next step here, so the sheet closes after adding.
        .sheet(isPresented: $adding) { LogoSheet(account: nil, provider: addingFor, offersDock: false) }
        .sheet(item: $editing) { LogoSheet(account: $0, offersDock: false) }
        .onChange(of: page) { _, now in if now != 1 { PermissionHelper.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from System Settings: check again.
            if page == 1, appManagement == .blocked { recheck() }
        }
    }

    // MARK: Hero

    @ViewBuilder private var hero: some View {
        switch page {
        case 0: HeroStack(icons: [NSApp.applicationIconImage], behind: SampleIcons.plain, size: 148)
        case 1: PermissionHero(allowed: appManagement == .allowed)
        case 2: HeroStack(icons: SampleIcons.work.reversed(), size: 150)
        default: HeroStack(icons: SampleIcons.work.reversed(), size: 140, trailingPlus: true)
        }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Your AI accounts, side by side")
            subtitle("Personal and work, each signed in and open at once.")
            VStack(alignment: .leading, spacing: 20) {
                feature("person.2.fill", "Separate sign-ins", "Chats and settings stay with their account.")
                feature("app.badge.fill", "A logo on each icon", "See which one is which in the Dock.")
                feature("macwindow.on.rectangle", "No signing out", "Switch accounts by switching windows.")
            }
            .padding(.top, 32)
            WorksWith()
                .padding(.top, 34)
        }
    }

    private var requirements: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("One permission")
            subtitle("App Management lets an open account show its logo in the Dock.")
            if !model.hasApp {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.clay)
                    Text("No apps to set up yet.")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white)
                    Spacer()
                    ForEach(Provider.all.filter { $0.isAvailable && $0.download != nil }) { provider in
                        Link("Get \(provider.name)", destination: provider.download!)
                            .buttonStyle(PillButtonStyle())
                    }
                    Button("Check") { model.load(); if model.hasApp { recheck() } }
                        .buttonStyle(PillButtonStyle())
                }
                .padding(12)
                .glass()
                .padding(.top, 20)
            }
            SettingsMock(allowed: appManagement == .allowed, checking: appManagement == .checking)
                .padding(.top, 22)
            if appManagement != .allowed {
                HStack(spacing: 14) {
                    step(1, "Open Settings")
                    step(2, "Turn it on")
                    step(3, "Come back")
                }
                .padding(.top, 14)
                .transition(.opacity)
            }
            note("It only changes the copies this app makes.")
        }
        .animation(.snappy, value: appManagement)
        .onAppear { if appManagement == .unknown, model.hasApp { recheck() } }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(spacing: 6) {
            Text("\(n)")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.plum)
                .frame(width: 17, height: 17)
                .background(Circle().fill(.white.opacity(0.85)))
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var dock: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Find your accounts")
            subtitle("Where you'd like to find them. You can change this any time.")
            // The accounts just added, or made-up ones when there are none yet.
            DockOptionCards(accounts: model.accounts.isEmpty ? nil : model.accounts, inDock: $dockApps, folder: $dockFolder,
                            menuBar: $menuBarIcon)
            .padding(.top, 22)
            ReachOptions()
                .padding(.top, 12)
        }
    }

    /// True once there's an account besides the Personal ones.
    private var hasAdded: Bool { model.accounts.contains { !$0.isPersonal } }

    private var firstAccount: some View {
        VStack(alignment: .leading, spacing: 0) {
            title(hasAdded ? "Your accounts" : "Add your first account")
            subtitle(hasAdded
                     ? "They're ready. Add more any time."
                     : "Personal is the sign-in you use now. Add one for work or a client.")
            // Only what works: each app that has accounts or can have them.
            VStack(spacing: 8) {
                ForEach(model.ready) { provider in
                    ProviderRow(provider: provider, accounts: model.accounts.filter { $0.provider == provider },
                                add: { add(for: provider) }, edit: { editing = $0 })
                }
            }
            .padding(.top, 22)
            Button { add(for: nil) } label: {
                Label(hasAdded ? "Add Another" : "Add Account", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle(prominent: !hasAdded, large: true))
            .disabled(!model.hasApp)
            .padding(.top, 18)
            let blocked = Provider.all.filter { !$0.isAvailable && $0.isInstalled }.map(\.name)
            if !blocked.isEmpty {
                note("\(ListFormatter.localizedString(byJoining: blocked)) can't be added: \(blocked.count == 1 ? "it keeps" : "each keeps") just one sign-in for this Mac.")
            }
        }
    }

    private func add(for provider: Provider?) {
        countBeforeAdding = model.accounts.count
        addingFor = provider
        adding = true
    }

    // MARK: Footer

    /// The step dots on the left, under the text; Back and the main button on the right.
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
            if page == 1, appManagement == .blocked {
                Button("Skip") { go(2) }
                    .buttonStyle(PillButtonStyle(large: true))
            } else if page > 0 {
                Button("Back") { go(page - 1) }
                    .buttonStyle(PillButtonStyle(large: true))
            }
            Button(primaryTitle, action: next)
                .buttonStyle(PillButtonStyle(prominent: !(page == 3 && !hasAdded), large: true))
                .keyboardShortcut(.defaultAction)
                .disabled(page == 1 && (!model.hasApp || appManagement == .checking))
        }
    }

    private var primaryTitle: String {
        switch page {
        case 0: "Get Started"
        case 1: appManagement == .blocked ? "Open Settings" : appManagement == .checking ? "Checking…" : "Continue"
        case 2: "Continue"
        default: hasAdded ? "Done" : "Skip for Now"
        }
    }

    private func next() {
        switch page {
        case 1 where appManagement == .blocked:
            openSettings()
        case 2:
            // The Dock choices apply now; accounts added next join them (Model.add).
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
        // `-ScreenshotPermission blocked` shows that state without checking (scripts/screenshots.sh).
        if UserDefaults.standard.string(forKey: "ScreenshotPermission") == "blocked" { appManagement = .blocked; return }
        appManagement = .checking
        Task {
            let result = await AppManagement.check()
            withAnimation(.snappy) { appManagement = result }
            // Not allowed yet: open Settings at the right page, with the drag helper,
            // once per visit to this step.
            if result == .blocked, !openedSettings {
                openedSettings = true
                openSettings()
            }
        }
    }

    /// System Settings at App Management, plus the panel with AI Accounts' icon to drag
    /// into its list; both go away once the permission is on.
    private func openSettings() {
        PermissionHelper.start {
            withAnimation(.snappy) { appManagement = .allowed }
        }
    }

    // MARK: Pieces

    private func title(_ s: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(page == pages - 1 ? "Last step" : "Step \(page + 1) of \(pages)")
                .font(.system(size: 11.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(page == pages - 1 ? Theme.teal : .white.opacity(0.5))
            Text(s)
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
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
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .glass(radius: 12)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.62))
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
}

/// One app on the last setup step, with its accounts' own icons overlapping and
/// how many there are, or a small Add when it has none yet.
private struct ProviderRow: View {
    let provider: Provider
    let accounts: [Account]
    let add: () -> Void
    let edit: (Account) -> Void
    @State private var open = false
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                if accounts.isEmpty { add() } else { withAnimation(.snappy(duration: 0.25)) { open.toggle() } }
            } label: { header }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            if open {
                VStack(spacing: 0) {
                    ForEach(accounts) { account in
                        Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 54)
                        AccountLine(account: account) { edit(account) }
                    }
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 54)
                    Button(action: add) {
                        HStack(spacing: 12) {
                            Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).frame(width: 30)
                            Text("Add \(provider.name) account").font(.system(size: 12.5, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .glass(radius: 12, highlighted: hovering || open)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: provider.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 30)
            Text(provider.name)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            if accounts.isEmpty {
                Text("Add")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
            } else {
                HStack(spacing: -8) {
                    ForEach(Array(accounts.prefix(4).enumerated()), id: \.offset) { i, account in
                        Image(nsImage: account.icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 26, height: 26)
                            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                            .zIndex(Double(-i))
                    }
                    if accounts.count > 4 {
                        Text("+\(accounts.count - 4)")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(.white.opacity(0.18)))
                            .padding(.leading, 12)
                    }
                }
                Text(accounts.count == 1 ? "1 account" : "\(accounts.count) accounts")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit()
                    .frame(minWidth: 72, alignment: .trailing)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

/// One account under its app in the last step, with Edit.
private struct AccountLine: View {
    let account: Account
    let edit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: account.icon).resizable().interpolation(.high).frame(width: 30, height: 30)
            Text(account.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
            Spacer()
            Button("Edit", action: edit).buttonStyle(PillButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
}

/// "Works with" and the supported apps' icons in a row: what this app runs, at a glance.
private struct WorksWith: View {
    private let apps = Provider.all.filter(\.isAvailable)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Works with")
                .font(.system(size: 11.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 10) {
                ForEach(apps) { provider in
                    // Every icon in the macOS shape, so a full-bleed one (Kimi's) isn't bigger.
                    Image(nsImage: BadgeIcon.iconShaped(provider.icon))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 40, height: 40)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                        .help(provider.name)
                        .accessibilityLabel(provider.name)
                }
            }
        }
    }
}
