import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: Model
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        ZStack {
            Backdrop()
            if onboarded {
                MainView()
                    .transition(.opacity)
            } else {
                OnboardingView { withAnimation(.easeInOut(duration: 0.4)) { onboarded = true } }
                    .transition(.opacity)
            }
        }
        .frame(minWidth: 860, idealWidth: 960, maxWidth: .infinity, minHeight: 600, idealHeight: 740, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .alert("Something went wrong", isPresented: .init(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.load()
        }
    }
}

struct MainView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var updater: Updater
    // `-ScreenshotAddSheet YES` opens the add sheet at launch, and
    // `-ScreenshotEditLogo <name>` an account's logo sheet (scripts/screenshots.sh).
    @State private var adding = UserDefaults.standard.bool(forKey: "ScreenshotAddSheet")
    @State private var demoInDock = false
    @State private var demoFolder = false
    @State private var editing: Account?

    var body: some View {
        HStack(spacing: 0) {
            hero
                .frame(width: 360)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.trailing, 36)
                .padding(.top, 44)
                .padding(.bottom, 28)
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 8) {
                if case .ready(let version) = updater.state {
                    Button { updater.installAndRelaunch() } label: {
                        Label("Update to \(version)", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                    .help("Restarts with the new version")
                    .transition(.scale.combined(with: .opacity))
                }
                // The launchers work without this window, so closing it is "done".
                Button("Done") { NSApp.keyWindow?.performClose(nil) }
                    .buttonStyle(PillButtonStyle())
                    .keyboardShortcut("w", modifiers: .command)
            }
            .animation(.snappy, value: updater.state)
            .padding(.top, 14)
            .padding(.trailing, 18)
        }
        .sheet(isPresented: $adding) { LogoSheet(account: nil) }
        .onReceive(NotificationCenter.default.publisher(for: .addAccount)) { _ in adding = true }
        .sheet(item: $editing) { LogoSheet(account: $0) }
        .onAppear {
            if let name = UserDefaults.standard.string(forKey: "ScreenshotEditLogo") {
                editing = model.accounts.first { $0.name == name }
            }
        }
    }

    private var openCount: Int { model.accounts.filter(model.isRunning).count }

    private var hero: some View {
        VStack(spacing: 22) {
            Spacer()
            if model.accounts.isEmpty {
                HeroStack(icons: SampleIcons.plain.reversed())
            } else {
                // Other apps on this Mac sit behind the accounts, plain.
                HeroStack(icons: heroIcons,
                          behind: Provider.all.filter { $0.isAvailable && !model.providersInUse.contains($0) }.map(\.icon))
            }
            HStack(spacing: 7) {
                StatusDot(on: openCount > 0)
                Text(heroStatus)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glass(radius: 20)
            .animation(.snappy, value: openCount)
            Spacer()
        }
    }

    /// Up to three accounts for the front of the stack, taking turns between apps
    /// so the mix shows; the last one sits in the middle.
    private var heroIcons: [NSImage] {
        var queues = model.providersInUse.map { p in model.accounts.filter { $0.provider == p } }
        var picked: [Account] = []
        while picked.count < 3, queues.contains(where: { !$0.isEmpty }) {
            for i in queues.indices where !queues[i].isEmpty && picked.count < 3 { picked.append(queues[i].removeFirst()) }
        }
        return picked.reversed().map(\.icon)
    }

    private var heroStatus: String {
        guard model.hasApp else { return "No apps found" }
        let n = model.accounts.count
        if openCount == 0 { return n == 1 ? "1 account" : "\(n) accounts" }
        return "\(openCount) of \(n) open"
    }

    /// Providers with accounts. Their names head the list only when there's more than one.
    private var sections: [Provider] { model.providersInUse }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Accounts")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
            Text("Each one has its own sign-in. Open as many as you like.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.65))
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)

            if model.hasApp {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(sections) { provider in
                            if sections.count > 1 {
                                SectionLabel(provider: provider)
                                    .padding(.top, provider == sections.first ? 0 : 6)
                            }
                            ForEach(model.accounts.filter { $0.provider == provider }) { account in
                                AccountRow(account: account, running: model.isRunning(account), editLogo: { editing = account })
                            }
                        }
                    }
                    .padding(.top, 2)
                    // Room under the last row, so the fade below only covers rows
                    // when the list runs on past the window.
                    .padding(.bottom, 22)
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                // The list takes whatever height the window gives it.
                .frame(maxHeight: .infinity, alignment: .top)
                .layoutPriority(1)
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 22)
                    }
                }
                .padding(.top, 18)

                Button { adding = true } label: {
                    Label("Add Account", systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle())
                .keyboardShortcut("n", modifiers: .command)
                .help("Add an account (⌘N)")
                .padding(.top, 14)

                Spacer(minLength: 16)
                dockSettings
            } else {
                MissingApps()
                    .padding(.top, 24)
                Spacer()
            }
        }
    }

    /// True when the rows don't all fit.

    private var dockSettings: some View {
        // For scripts/screenshots.sh, without touching the real Dock:
        // `-ScreenshotDockOn YES` shows both on; `-ScreenshotDemo YES` plays them switching on.
        let still = UserDefaults.standard.bool(forKey: "ScreenshotDockOn")
        let demo = UserDefaults.standard.bool(forKey: "ScreenshotDemo")
        return DockOptionCards(
            accounts: model.accounts,
            inDock: still ? .constant(true) : demo ? $demoInDock : .init(get: { model.inDock }, set: { model.setInDock($0) }),
            folder: still ? .constant(true) : demo ? $demoFolder : .init(get: { model.folderInDock }, set: { model.setFolderInDock($0) }),
            compact: true
        )
        .task {
            guard demo else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            demoInDock = true
            try? await Task.sleep(for: .milliseconds(1600))
            demoFolder = true
        }
    }
}

/// A provider's name over its accounts, with its app's icon.
private struct SectionLabel: View {
    let provider: Provider
    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: provider.icon).resizable().interpolation(.high).frame(width: 14, height: 14)
            Text(provider.name)
                .font(.system(size: 11.5, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.leading, 4)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Shown when none of the apps is installed: where to get them.
struct MissingApps: View {
    @EnvironmentObject var model: Model

    var body: some View {
        let wanted = Provider.all.filter { $0.isAvailable && $0.download != nil }
        VStack(alignment: .leading, spacing: 12) {
            Text("Install \(wanted.map(\.name).formatted(.list(type: .or))) first.")
                .font(.system(size: 13.5))
                .foregroundStyle(.white.opacity(0.75))
            HStack(spacing: 8) {
                ForEach(wanted) { provider in
                    Link("Get \(provider.name)", destination: provider.download!)
                        .buttonStyle(PillButtonStyle(prominent: true))
                }
                Button("Check Again") { model.load() }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }
}

struct AccountRow: View {
    @EnvironmentObject var model: Model
    let account: Account
    let running: Bool
    let editLogo: () -> Void
    @State private var confirmingRemove = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: account.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 38, height: 38)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(account.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    StatusDot(on: running)
                    Text(running ? "Open" : account.isPersonal ? "Your usual sign-in" : "Closed")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer(minLength: 8)
            Button(running ? "Show" : "Open") { model.open(account) }
                .buttonStyle(PillButtonStyle(prominent: !running && hovering))
                .help(running ? "Bring \(account.provider.name) \(account.name) forward" : "Open \(account.provider.name) \(account.name)")
            Menu {
                if !account.isPersonal {
                    Button("Change Logo…", action: editLogo)
                }
                OpenAtLoginToggle(account: account)
                Button("Show Data in Finder") { model.showData(account) }
                if running {
                    Button("Quit") { model.quit(account) }
                }
                if !account.isPersonal {
                    Divider()
                    Button("Remove…", role: .destructive) { confirmingRemove = true }
                        .disabled(running)
                }
            } label: {
                MoreLabel()
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            .accessibilityLabel("More for \(account.name)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glass(radius: 14, highlighted: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onTapGesture(count: 2) { model.open(account) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(account.provider.name) \(account.name), \(running ? "open" : "closed")")
        .confirmationDialog("Remove \(account.name)?", isPresented: $confirmingRemove) {
            Button("Remove") { model.remove(account, deleteData: false) }
            Button("Remove and Move Data to Trash", role: .destructive) { model.remove(account, deleteData: true) }
        } message: {
            Text("Keep the data and you can add it back later, still signed in.")
        }
    }
}

/// The ⋯ of a row's menu, with a soft circle behind it on hover.
private struct MoreLabel: View {
    @State private var hovering = false
    var body: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.7))
            .frame(width: 28, height: 28)
            .background(Circle().fill(.white.opacity(hovering ? 0.12 : 0)))
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
