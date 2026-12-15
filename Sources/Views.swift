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
        .frame(width: 860, height: 540)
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
    // `-ScreenshotAddSheet YES` opens the add sheet at launch (scripts/screenshots.sh).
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
        .sheet(item: $editing) { LogoSheet(account: $0) }
    }

    private var openCount: Int { model.accounts.filter(model.isRunning).count }

    private var hero: some View {
        VStack(spacing: 18) {
            Spacer()
            if model.claudeInstalled {
                HeroStack(icons: model.accounts.map(\.icon))
            } else {
                Orb(symbol: "arrow.down.app")
            }
            HStack(spacing: 7) {
                StatusDot(on: openCount > 0)
                Text(model.claudeInstalled
                     ? (openCount == 0 ? "\(model.accounts.count) accounts" : "\(openCount) of \(model.accounts.count) open")
                     : "Claude Desktop not found")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glass(radius: 20)
            Spacer()
        }
    }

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

            if model.claudeInstalled {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(model.accounts) { account in
                            AccountRow(account: account, running: model.isRunning(account), editLogo: { editing = account })
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
                .frame(maxHeight: 186)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)

                Button { adding = true } label: {
                    Label("Add Account", systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 14)

                Spacer(minLength: 16)
                dockSettings
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Install Claude Desktop first.")
                        .foregroundStyle(.white.opacity(0.75))
                    HStack {
                        Link("Get Claude Desktop", destination: URL(string: "https://claude.ai/download")!)
                            .buttonStyle(PillButtonStyle(prominent: true))
                        Button("Check Again") { model.load() }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                .padding(.top, 24)
                Spacer()
            }
        }
    }

    private var dockSettings: some View {
        // For scripts/screenshots.sh, without touching the real Dock:
        // `-ScreenshotDockOn YES` shows both on; `-ScreenshotDemo YES` plays them switching on.
        let still = UserDefaults.standard.bool(forKey: "ScreenshotDockOn")
        let demo = UserDefaults.standard.bool(forKey: "ScreenshotDemo")
        return DockOptionCards(
            icons: model.accounts.map(\.icon),
            names: model.accounts.map(\.name),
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
                HStack(spacing: 6) {
                    StatusDot(on: running)
                    Text(running ? "Open" : account.isPersonal ? "Your usual sign-in" : "Closed")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer()
            Button(running ? "Show" : "Open") { model.open(account) }
                .buttonStyle(PillButtonStyle(prominent: !running))
            Menu {
                if !account.isPersonal {
                    Button("Change Logo…", action: editLogo)
                }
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
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glass(radius: 14, highlighted: hovering)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onTapGesture(count: 2) { model.open(account) }
        .confirmationDialog("Remove \(account.name)?", isPresented: $confirmingRemove) {
            Button("Remove") { model.remove(account, deleteData: false) }
            Button("Remove and Move Data to Trash", role: .destructive) { model.remove(account, deleteData: true) }
        } message: {
            Text("Keep the data and you can add it back later, still signed in.")
        }
    }
}

