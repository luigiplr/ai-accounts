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
    // `-ScreenshotEdit <name>` an account's edit sheet, and `-ScreenshotDock YES` the
    // Dock options (scripts/screenshots.sh).
    @State private var adding = UserDefaults.standard.bool(forKey: "ScreenshotAddSheet")
    /// The app the add sheet starts with, when it was opened from that app's card.
    @State private var addingFor: Provider?
    @State private var editing: Account?

    /// The right-hand column's trailing edge.
    private let edge: CGFloat = 28

    /// The account list, or the Dock page in its place (after adding an account,
    /// from the Dock button, or from View, Dock Options…), sliding in from the right.
    var body: some View {
        ZStack {
            if model.showingDockOptions {
                DockPage { withAnimation(.snappy(duration: 0.35)) { model.showingDockOptions = false } }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                HStack(spacing: 0) {
                    hero
                        .frame(width: 360)
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.trailing, edge)
                        .padding(.top, 48)
                        .padding(.bottom, 24)
                }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.35), value: model.showingDockOptions)
        .sheet(isPresented: $adding) { LogoSheet(account: nil, provider: addingFor) }
        .onReceive(NotificationCenter.default.publisher(for: .addAccount)) { _ in addingFor = nil; adding = true }
        .sheet(item: $editing) { LogoSheet(account: $0) }
        .onAppear {
            if let name = UserDefaults.standard.string(forKey: "ScreenshotEdit") {
                editing = model.accounts.first { $0.title == name }
            }
            if UserDefaults.standard.bool(forKey: "ScreenshotDock") { model.showingDockOptions = true }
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

    /// The fade at each end of the list. The list is padded by as much, so a list
    /// that fits never has a row under a fade.
    private let fade: CGFloat = 16

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Accounts")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Each one has its own sign-in.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if case .ready(let version) = updater.state {
                    Button { updater.installAndRelaunch() } label: {
                        Label("Update to \(version)", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                    .help("Restarts with the new version")
                    .transition(.scale.combined(with: .opacity))
                }
                if model.hasApp {
                    Button { model.showingDockOptions = true } label: {
                        Image(systemName: "dock.rectangle")
                    }
                    .buttonStyle(PillButtonStyle())
                    .help("Dock options")
                    .accessibilityLabel("Dock options")
                    Button { add(nil) } label: {
                        Label("Add", systemImage: "plus")
                    }
                    .buttonStyle(PillButtonStyle())
                    .keyboardShortcut("n", modifiers: .command)
                    .help("Add an account (⌘N)")
                }
            }
            .animation(.snappy, value: updater.state)

            if model.hasApp {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(model.providersListed) { provider in
                            ProviderCard(provider: provider,
                                         accounts: model.listed(provider),
                                         edit: { editing = $0 },
                                         add: { add(provider) })
                                .transition(.opacity)
                        }
                    }
                    .padding(.vertical, fade)
                    .animation(.snappy(duration: 0.3), value: (model.accounts + model.hiddenAccounts).map(\.id))
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                // Rows past either end fade out, so it's clear the list goes on.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: fade)
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: fade)
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.top, 8)
            } else {
                MissingApps()
                    .padding(.top, 24)
                Spacer()
            }
            // The same pinned footer as setup's and the Dock page's. The launchers work
            // without this window, so Done just closes it.
            HStack {
                Spacer()
                Button("Done") { NSApp.keyWindow?.performClose(nil) }
                    .buttonStyle(PillButtonStyle(prominent: true, large: true))
                    .keyboardShortcut("w", modifiers: .command)
            }
            .padding(.top, 12)
        }
    }

    private func add(_ provider: Provider?) {
        addingFor = provider
        adding = true
    }
}

/// One app's accounts as an inset-grouped list: its name above, then one glass card
/// with a row per account and a last row to add another.
private struct ProviderCard: View {
    let provider: Provider
    let accounts: [Account]
    let edit: (Account) -> Void
    let add: () -> Void
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(provider: provider)
            VStack(spacing: 0) {
                ForEach(Array(accounts.enumerated()), id: \.element.id) { i, account in
                    AccountRow(account: account, running: model.isRunning(account), edit: { edit(account) })
                        .overlay(alignment: .top) { if i > 0 { Hairline().padding(.leading, AccountRow.textInset) } }
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
                AddRow(provider: provider, action: add)
                    .overlay(alignment: .top) { Hairline().padding(.leading, AccountRow.textInset) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .glass(radius: 14)
        }
    }
}

/// A divider between rows: half a point, so it reads as a line, not a border.
private struct Hairline: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5)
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
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.leading, 12)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The last row of a provider's card: adds an account for that app.
private struct AddRow: View {
    let provider: Provider
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: AccountRow.spacing) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: AccountRow.iconSize)
                Text("Add \(provider.name) account")
                    .font(.system(size: 12.5, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(hovering ? 0.9 : 0.6))
            .padding(.horizontal, AccountRow.padding)
            .frame(height: 40)
            .background(Rectangle().fill(.white.opacity(hovering ? 0.06 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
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
    let edit: () -> Void
    @State private var confirmingRemove = false
    @State private var hovering = false

    /// Shared with the card's add row and dividers, so their edges line up.
    static let padding: CGFloat = 12, iconSize: CGFloat = 40, spacing: CGFloat = 12
    static var textInset: CGFloat { padding + iconSize + spacing }

    /// A hidden account, faded until it's opened.
    private var dimmed: Bool { account.hidden && !running }

    var body: some View {
        HStack(spacing: Self.spacing) {
            Image(nsImage: account.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Self.iconSize, height: Self.iconSize)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .saturation(dimmed ? 0 : 1)
                .opacity(dimmed ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    StatusDot(on: running)
                    Text(running ? "Open" : account.hidden ? "Hidden from the menu bar and Dock"
                         : account.isPersonal ? "Your usual sign-in" : "Closed")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
                .animation(.easeOut(duration: 0.2), value: running)
            }
            .opacity(dimmed ? 0.5 : 1)
            Spacer(minLength: 8)
            // The same width open or closed, so nothing moves when it opens.
            Button { model.open(account) } label: {
                Text(running ? "Show" : "Open").frame(minWidth: 36)
            }
            .buttonStyle(PillButtonStyle(prominent: hovering))
            .help(running ? "Bring \(account.provider.name) \(account.title) forward" : "Open \(account.provider.name) \(account.title)")
            Menu {
                // Editing moves and rewrites the launcher where it isn't while hidden.
                Button("Edit…", action: edit)
                    .disabled(account.hidden)
                if !account.hidden { OpenAtLoginToggle(account: account) }
                Button("Show Data in Finder") { model.showData(account) }
                if running {
                    Button("Quit") { model.quit(account) }
                }
                Divider()
                if account.hidden {
                    Button("Show in Menu Bar and Dock") { model.unhide(account) }
                } else {
                    Button("Hide from Menu Bar and Dock") { model.hide(account) }
                }
                if !account.isPersonal {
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
            .accessibilityLabel("More for \(account.title)")
        }
        .padding(.horizontal, Self.padding)
        .padding(.vertical, 8)
        .background(Rectangle().fill(.white.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .onTapGesture(count: 2) { model.open(account) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(account.provider.name) \(account.title), \(running ? "open" : "closed")")
        .confirmationDialog("Remove \(account.title)?", isPresented: $confirmingRemove) {
            Button("Remove") { model.remove(account, deleteData: false) }
            Button("Remove and Move Data to Trash", role: .destructive) { model.remove(account, deleteData: true) }
        } message: {
            // Adding it back finds the data by the name it was first added under.
            Text(account.key == account.title
                 ? "Keep the data and you can add it back later, still signed in."
                 : "Keep the data and you can add it back later as \(account.key), still signed in.")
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
