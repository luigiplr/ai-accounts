import SwiftUI

/// The Dock options with the real accounts in the pictures; each switch changes the
/// Dock straight away. Set like setup's pages.
struct DockStep: View {
    @EnvironmentObject var model: Model
    var title = "Find your accounts"
    // For scripts/screenshots.sh, without touching the real Dock:
    // `-ScreenshotDockOn YES` shows both on; `-ScreenshotDemo YES` plays them switching on.
    private let still = UserDefaults.standard.bool(forKey: "ScreenshotDockOn")
    private let demo = UserDefaults.standard.bool(forKey: "ScreenshotDemo")
    @State private var demoInDock = false
    @State private var demoFolder = false
    @AppStorage(Reach.Key.menuBarIcon) private var menuBarIcon = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
            Text("Where you'd like to find your accounts. You can change this any time.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            DockOptionCards(
                accounts: model.accounts.isEmpty ? nil : model.accounts,
                inDock: still ? .constant(true) : demo ? $demoInDock : .init(get: { model.inDock }, set: { model.setInDock($0) }),
                folder: still ? .constant(true) : demo ? $demoFolder : .init(get: { model.folderInDock }, set: { model.setFolderInDock($0) }),
                menuBar: still ? .constant(true) : $menuBarIcon
            )
            .padding(.top, 26)
            ReachOptions()
                .padding(.top, 12)
            Text("The Dock reloads for a second when it changes.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 12)
        }
        .task {
            guard demo else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            demoInDock = true
            try? await Task.sleep(for: .milliseconds(1600))
            demoFolder = true
        }
    }
}

/// The Dock as a page of the main window, laid out like setup's pages: a hero on
/// the left, the options, and a footer pinned to the bottom. It follows adding an
/// account when an option is off, and opens from the Dock button and the View menu.
struct DockPage: View {
    /// Back to the account list. The switches apply as they change, so Back and
    /// Done both just return.
    let close: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            DockPageHero()
                .frame(width: 360)
            VStack(alignment: .leading, spacing: 0) {
                DockStep()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack(spacing: 10) {
                    Button("Back", action: close)
                        .buttonStyle(PillButtonStyle(large: true))
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Done", action: close)
                        .buttonStyle(PillButtonStyle(prominent: true, large: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.trailing, 40)
            .padding(.top, 64)
            .padding(.bottom, 28)
        }
    }
}

/// The Dock page's hero: the person's own badged accounts, fanned.
private struct DockPageHero: View {
    @EnvironmentObject var model: Model
    var body: some View {
        HeroStack(icons: model.accounts.isEmpty ? SampleIcons.work.reversed() : Array(model.accounts.map(\.icon).prefix(5)), size: 150)
    }
}

/// The two Dock options as small cards, each with a live miniature of the Dock
/// showing what the option does: icons hopping into the Dock, or a stack by
/// Downloads (one per app) that fans out like the real one.
struct DockOptionCards: View {
    /// Real accounts, or nil in setup, which shows each app with made-up badges.
    let accounts: [Account]?
    @Binding var inDock: Bool
    @Binding var folder: Bool
    /// The menu bar option as a third card, where the page offers it.
    var menuBar: Binding<Bool>? = nil
    var compact = false

    /// One stack per provider that has accounts, in the Dock's order.
    private var stacks: [StackPreview.Group] {
        guard let accounts else {
            return Provider.all.map { provider in
                let sample = SampleIcons.stack(provider)
                return .init(id: provider.id, icons: sample.icons, names: sample.names)
            }
        }
        return Provider.all.compactMap { provider in
            let mine = accounts.filter { $0.provider == provider }
            return mine.isEmpty ? nil : .init(id: provider.id, icons: mine.map(\.icon),
                                              names: mine.map { "\(provider.name) \($0.title)" })
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            card(title: "In the Dock", detail: "An icon each", on: $inDock) {
                PinnedPreview(icons: accounts?.map(\.icon) ?? SampleIcons.pinned, on: inDock)
            }
            card(title: "By Downloads", detail: stacks.count > 1 ? "A stack per app" : "In a stack", on: $folder) {
                StackPreview(groups: stacks.isEmpty ? [.init(id: "none", icons: [], names: [])] : stacks, on: folder,
                             step: compact ? 15.5 : 19)
            }
            if let menuBar {
                card(title: "Menu bar", detail: "One click away", on: menuBar) {
                    MenuBarPreview(icons: Array((accounts?.map(\.icon) ?? SampleIcons.work).prefix(3)), on: menuBar.wrappedValue)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func card<Preview: View>(title: String, detail: String, on: Binding<Bool>,
                                     @ViewBuilder preview: () -> Preview) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            preview()
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 104 : 120, alignment: .bottom)
                .background(Desktop(on: on.wrappedValue))
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Toggle(title, isOn: on)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(Theme.teal)
            }
            .padding(.horizontal, 2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .glass(radius: 14, highlighted: on.wrappedValue)
        .contentShape(Rectangle())
        .onTapGesture { on.wrappedValue.toggle() }
        .animation(.easeOut(duration: 0.2), value: on.wrappedValue)
    }
}

/// A sliver of screen behind each mini Dock, so the room the fan needs reads as
/// a desktop rather than an empty box.
private struct Desktop: View {
    let on: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(LinearGradient(colors: [Theme.indigo.opacity(on ? 0.55 : 0.35), Theme.clay.opacity(on ? 0.32 : 0.18)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }
}

/// A slice of Dock. Other apps are blank tiles; the accounts hop in when on.
private struct PinnedPreview: View {
    let icons: [NSImage]
    let on: Bool
    private let tile: CGFloat = 22

    var body: some View {
        MiniDock {
            ForEach(0..<2, id: \.self) { _ in OtherApp(size: tile) }
            ForEach(Array(icons.prefix(3).enumerated()), id: \.offset) { i, icon in
                ZStack {
                    RoundedRectangle(cornerRadius: tile * 0.24, style: .continuous)
                        .strokeBorder(.white.opacity(on ? 0 : 0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaleEffect(on ? 1.12 : 0.4)
                        .opacity(on ? 1 : 0)
                        .offset(y: on ? 0 : -18)
                        .animation(.spring(response: 0.42, dampingFraction: 0.58).delay(on ? Double(i) * 0.08 : 0), value: on)
                }
                .frame(width: tile, height: tile)
                .overlay(alignment: .bottom) {
                    // The running dot, for the first one: it's open.
                    if i == 0 {
                        Circle().fill(.white.opacity(on ? 0.85 : 0)).frame(width: 3, height: 3).offset(y: 5)
                    }
                }
            }
            ForEach(0..<1, id: \.self) { _ in OtherApp(size: tile) }
        }
    }
}

/// The right end of the Dock: Downloads, then a stack for each app's accounts.
/// A stack fans out on hover, and the first one once when switched on.
private struct StackPreview: View {
    struct Group: Identifiable {
        let id: String
        let icons: [NSImage]
        let names: [String]
    }

    let groups: [Group]
    let on: Bool
    /// How far apart the fanned items sit: closer in the main window, where the
    /// card is shorter.
    let step: CGFloat
    private let tile: CGFloat = 22

    var body: some View {
        MiniDock {
            OtherApp(size: tile)
            Rectangle().fill(.white.opacity(0.25)).frame(width: 1, height: tile * 0.9)
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: tile * 0.62))
                .foregroundStyle(.white, Color(red: 0.25, green: 0.55, blue: 0.95))
                .frame(width: tile, height: tile)
                .background(RoundedRectangle(cornerRadius: tile * 0.24, style: .continuous).fill(Color(red: 0.36, green: 0.62, blue: 0.98).opacity(0.35)))
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, group in
                FanStack(icons: group.icons, names: group.names, on: on, fansWhenSwitchedOn: i == 0, tile: tile, step: step)
                    .zIndex(Double(10 + groups.count - i))
            }
            Image(systemName: "trash.fill")
                .font(.system(size: tile * 0.5))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: tile, height: tile)
        }
    }
}

/// One Dock stack that fans out like the real one.
private struct FanStack: View {
    let icons: [NSImage]
    let names: [String]
    let on: Bool
    let fansWhenSwitchedOn: Bool
    let tile: CGFloat
    let step: CGFloat
    // `-ScreenshotFan YES` holds the first stack open (scripts/screenshots.sh).
    @State private var fanned = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = Array(icons.prefix(3))
        // Fanned, the items rise in an arc that bends gently right, each with its name
        // beside it, and "Open in Finder" on top, like the real stack.
        let count = shown.count + 1
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: tile * 0.24, style: .continuous)
                .strokeBorder(.white.opacity(on ? 0 : 0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                .frame(width: tile, height: tile)
            fanItem(level: count, label: "Open in Finder") {
                Image(systemName: "arrowshape.turn.up.right.fill")
                    .font(.system(size: tile * 0.42))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: tile, height: tile)
                    .background(Circle().fill(.white.opacity(0.25)))
            }
            .opacity(fanned ? 1 : 0)
            ForEach(Array(shown.enumerated()), id: \.offset) { i, icon in
                fanItem(level: shown.count - i, label: names.indices.contains(i) ? names[i] : "") {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: tile, height: tile)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
                .rotationEffect(.degrees(fanned ? 0 : Double(i - 1) * 6))
                .offset(x: fanned ? 0 : CGFloat(i - 1) * 1.5)
                .scaleEffect(on ? 1 : 0.4, anchor: .bottom)
                .opacity(on ? 1 : 0)
                .zIndex(Double(i))
            }
        }
        .frame(width: tile, height: tile)
        .animation(.spring(response: 0.45, dampingFraction: 0.72), value: fanned)
        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: on)
        .onHover { h in
            hovering = h
            fan(h && on)
        }
        .onAppear {
            if fansWhenSwitchedOn, UserDefaults.standard.bool(forKey: "ScreenshotFan") { fanned = true }
        }
        .onChange(of: on) { _, now in
            guard now, fansWhenSwitchedOn, !hovering else { fan(hovering && now); return }
            fan(true)
            Task {
                try? await Task.sleep(for: .milliseconds(1500))
                if !hovering { fan(false) }
            }
        }
    }

    /// One item of the fan: `level` 1 sits just above the Dock.
    private func fanItem<Icon: View>(level: Int, label: String, @ViewBuilder icon: () -> Icon) -> some View {
        let n = CGFloat(level)
        return icon()
            .overlay(alignment: .trailing) {
                Text(label)
                    .font(.system(size: 7.5, weight: .medium))
                    .foregroundStyle(Color(white: 0.15))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.white.opacity(0.92)).shadow(color: .black.opacity(0.2), radius: 2, y: 1))
                    .offset(x: -(tile + 4))
                    .opacity(fanned && !label.isEmpty ? 1 : 0)
                    .scaleEffect(fanned ? 1 : 0.6, anchor: .trailing)
            }
            // Like the Dock's own fan: a gentle curve to the right as it rises,
            // each item turned a little clockwise.
            .scaleEffect(fanned ? 0.8 : 1, anchor: .bottomTrailing)
            .rotationEffect(.degrees(fanned ? Double(n) * 1.6 : 0), anchor: .bottomTrailing)
            .offset(x: fanned ? n * n * 0.7 : 0, y: fanned ? -n * step : 0)
            .animation(.spring(response: 0.42, dampingFraction: 0.72).delay(fanned ? Double(level) * 0.03 : 0), value: fanned)
    }

    private func fan(_ open: Bool) {
        guard !reduceMotion else { return }
        fanned = open
    }
}

private struct MiniDock<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(alignment: .bottom, spacing: 6) { content }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 7)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(0.14))
                    .background(.ultraThinMaterial.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 1))
            }
    }
}

private struct OtherApp: View {
    let size: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(.white.opacity(0.16))
            .frame(width: size, height: size)
    }
}

/// A strip of menu bar with AI Accounts' icon among the system's, and, when on, its
/// panel dropping down with a few accounts, as the real one does.
private struct MenuBarPreview: View {
    let icons: [NSImage]
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Spacer()
                Image(nsImage: MenuBarIcon.image(open: true))
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 13, height: 12)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(on ? 0.22 : 0)))
                    .opacity(on ? 1 : 0.35)
                ForEach(["wifi", "battery.75percent", "magnifyingglass"], id: \.self) { name in
                    Image(systemName: name).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                Text("9:41").font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 10)
            .frame(height: 18)
            .background(.white.opacity(0.12))
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(icons.enumerated()), id: \.offset) { i, icon in
                        HStack(spacing: 6) {
                            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 15, height: 15)
                            RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.55)).frame(width: CGFloat(34 - i * 6), height: 4)
                            Spacer(minLength: 0)
                            Circle().fill(i == 0 ? Theme.teal : .clear).frame(width: 4, height: 4)
                        }
                    }
                }
                .padding(7)
                .frame(width: 92)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.plum.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.18)))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                .scaleEffect(on ? 1 : 0.9, anchor: .top)
                .opacity(on ? 1 : 0)
                .offset(y: on ? 0 : -6)
                .padding(.trailing, 22)
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75), value: on)
    }
}
