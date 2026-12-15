import SwiftUI

/// The menu bar icon and its panel: every account, grouped by app, one click from
/// open. On unless turned off in Settings; while it's on, the app stays running
/// after its window closes (Reach).
struct MenuBarScene: Scene {
    @ObservedObject var model: Model
    @AppStorage(Reach.Key.menuBarIcon) private var shown = true

    var body: some Scene {
        // Only Settings turns it off. macOS takes the icon out of the menu bar when
        // it's hidden there (a full menu bar, or Menu Bar settings), which would
        // otherwise turn the setting off with it.
        MenuBarExtra(isInserted: Binding(get: { shown }, set: { _ in })) {
            MenuBarPanel().environmentObject(model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject var model: Model
    var body: some View {
        let anyOpen = model.accounts.contains(where: Reach.isOpen)
        Image(nsImage: MenuBarIcon.image(open: anyOpen))
            .accessibilityLabel(anyOpen ? "AI Accounts, accounts open" : "AI Accounts")
    }
}

/// The menu bar glyph: the app icon's two cards, drawn as a template so it takes
/// the menu bar's own colour. The front card wears the person from the icon; the
/// back card fills in while an account is open.
@MainActor
enum MenuBarIcon {
    private static var cache: [Bool: NSImage] = [:]

    static func image(open: Bool) -> NSImage {
        if let image = cache[open] { return image }
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setFillColor(.black)
            ctx.setStrokeColor(.black)
            func fill(_ path: NSBezierPath, clear: Bool = false) {
                ctx.setBlendMode(clear ? .clear : .normal)
                ctx.addPath(path.cgPath)
                ctx.fillPath()
            }
            // The back card, up and to the right: an outline, or solid while an
            // account is open. Upright, unlike the icon's, so it stays sharp at 1x.
            let back = NSRect(x: 7, y: 6, width: 11, height: 11)
            if open {
                fill(NSBezierPath(roundedRect: back, xRadius: 3.4, yRadius: 3.4))
            } else {
                ctx.setLineWidth(1.5)
                ctx.addPath(NSBezierPath(roundedRect: back.insetBy(dx: 0.75, dy: 0.75), xRadius: 2.7, yRadius: 2.7).cgPath)
                ctx.strokePath()
            }
            // The front card, solid, with a clear gap around it.
            let front = NSRect(x: 1, y: 1, width: 12, height: 12)
            fill(NSBezierPath(roundedRect: front.insetBy(dx: -1.3, dy: -1.3), xRadius: 4.3, yRadius: 4.3), clear: true)
            fill(NSBezierPath(roundedRect: front, xRadius: 3, yRadius: 3))
            // The person, cut out of it.
            let head = NSPoint(x: front.midX, y: front.minY + 7.8)
            fill(NSBezierPath(ovalIn: NSRect(x: head.x - 1.95, y: head.y - 1.95, width: 3.9, height: 3.9)), clear: true)
            ctx.saveGState()
            ctx.clip(to: front.insetBy(dx: 1.4, dy: 1.4))
            fill(NSBezierPath(ovalIn: NSRect(x: front.midX - 3.6, y: front.minY + 0.4, width: 7.2, height: 4.8)), clear: true)
            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "AI Accounts"
        cache[open] = image
        return image
    }

    /// Shows the panel for a screenshot (`-ScreenshotMenuBar YES`), in a window
    /// of its own at the top right, since a full menu bar can hide the icon.
    static func showForScreenshot(model: Model) {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: MenuBarPanel().environmentObject(model))
        host.wantsLayer = true
        host.layer?.cornerRadius = 12
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .statusBar
        panel.isReleasedWhenClosed = false
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - panel.frame.width - 12, y: area.maxY - 6))
        }
        panel.orderFrontRegardless()
        screenshotPanel = panel
    }

    private static var screenshotPanel: NSPanel?
}

/// Colours for the panel, which follows the menu bar's light or dark look: the
/// app's dusk in the dark, a pale wash of it in the light.
private struct Palette {
    let dark: Bool
    let contrast: Bool

    var ink: Color { dark ? .white : Color(red: 0.12, green: 0.10, blue: 0.22) }
    var secondary: Color { ink.opacity(contrast ? 0.85 : 0.58) }
    var tertiary: Color { ink.opacity(contrast ? 0.7 : 0.4) }
    var hover: Color { dark ? .white.opacity(0.11) : Theme.indigo.opacity(0.08) }
    var hoverEdge: Color { dark ? .white.opacity(contrast ? 0.5 : 0.16) : Theme.indigo.opacity(contrast ? 0.45 : 0.12) }
    var hairline: Color { dark ? .white.opacity(contrast ? 0.35 : 0.1) : .black.opacity(contrast ? 0.3 : 0.08) }
    var dot: Color { dark ? Color(red: 0.36, green: 0.85, blue: 0.56) : Color(red: 0.12, green: 0.64, blue: 0.36) }
    var pill: Color { dark ? .white.opacity(0.14) : Theme.indigo.opacity(0.1) }

    @ViewBuilder var background: some View {
        if dark {
            Backdrop()
        } else {
            ZStack {
                Color.white.opacity(contrast ? 0.92 : 0.5)
                LinearGradient(colors: [Theme.indigo.opacity(0.13), Theme.plum.opacity(0.07), .clear],
                               startPoint: .topLeading, endPoint: .bottom)
                RadialGradient(colors: [Theme.clay.opacity(0.16), .clear],
                               center: UnitPoint(x: 0.15, y: 1.0), startRadius: 0, endRadius: 260)
            }
            .ignoresSafeArea()
        }
    }
}

/// What the menu bar icon opens.
struct MenuBarPanel: View {
    @EnvironmentObject var model: Model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var selection: Account.ID?
    @State private var appeared = false
    @StateObject private var window = WindowBox()

    private static let rowHeight: CGFloat = 44
    private static let headerHeight: CGFloat = 26
    private static let maxListHeight: CGFloat = 440

    private var palette: Palette { Palette(dark: scheme == .dark, contrast: contrast == .increased) }

    private var groups: [(provider: Provider, accounts: [Account])] {
        model.providersInUse.map { p in (p, model.accounts.filter { $0.provider == p }) }
    }

    var body: some View {
        let palette = palette
        VStack(spacing: 0) {
            header(palette)
            if model.accounts.isEmpty {
                empty(palette)
            } else {
                list(palette)
            }
            Rectangle().fill(palette.hairline).frame(height: 1)
            footer(palette)
        }
        .frame(width: 320)
        .background(palette.background)
        .opacity(appeared || reduceMotion ? 1 : 0)
        .offset(y: appeared || reduceMotion ? 0 : -3)
        .background(WindowReader(box: window))
        .onAppear {
            // `-ScreenshotSelected <name>` shows that row hovered.
            selection = UserDefaults.standard.string(forKey: "ScreenshotSelected")
                .flatMap { name in model.accounts.first { $0.title == name }?.id }
            model.refreshRunning()
            withAnimation(.easeOut(duration: 0.18)) { appeared = true }
            window.keys = { key in handle(key) }
        }
        .onDisappear { appeared = false }
    }

    // MARK: Parts

    private func header(_ palette: Palette) -> some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            Text("AI Accounts")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(palette.ink)
            Spacer()
            IconButton(symbol: "plus", palette: palette, help: "Add Account") { add() }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.top, 11)
        .padding(.bottom, 7)
    }

    private func list(_ palette: Palette) -> some View {
        let groups = groups
        let sectioned = groups.count > 1
        let height = CGFloat(model.accounts.count) * Self.rowHeight
            + (sectioned ? CGFloat(groups.count) * (Self.headerHeight + 3) : 0) + 12
        return ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups, id: \.provider.id) { group in
                        if sectioned { sectionHeader(group.provider, palette) }
                        ForEach(group.accounts) { account in
                            AccountMenuRow(account: account, palette: palette, selected: selection == account.id,
                                           height: Self.rowHeight) { open(account) }
                                .id(account.id)
                                .onHover { if $0 { selection = account.id } }
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.top, 2)
                .padding(.bottom, 10)
            }
            .scrollIndicators(height > Self.maxListHeight ? .automatic : .never)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(height, Self.maxListHeight))
            .onChange(of: selection) { _, id in if let id { scroller.scrollTo(id) } }
        }
    }

    private func sectionHeader(_ provider: Provider, _ palette: Palette) -> some View {
        HStack(spacing: 6) {
            Image(nsImage: provider.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 15, height: 15)
            Text(provider.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondary)
        }
        .frame(height: Self.headerHeight, alignment: .bottom)
        .padding(.leading, 9)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func empty(_ palette: Palette) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.rectangle.stack")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(palette.tertiary)
                .accessibilityHidden(true)
            Text("No accounts yet")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(palette.ink)
            Text("Add one to open it from here.")
                .font(.system(size: 12))
                .foregroundStyle(palette.secondary)
            Button("Add an Account") { add() }
                .buttonStyle(QuietPill(palette: palette, prominent: true))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }

    private func footer(_ palette: Palette) -> some View {
        HStack(spacing: 2) {
            Button("Open AI Accounts") { showApp() }
                .buttonStyle(QuietPill(palette: palette))
            Spacer()
            IconButton(symbol: "gearshape", palette: palette, help: "Settings") {
                window.close()
                NSApp.setActivationPolicy(.regular)
                NSApp.activate()
                openSettings()
            }
            Button { NSApp.terminate(nil) } label: {
                HStack(spacing: 5) {
                    Text("Quit")
                    Text("⌘Q").foregroundStyle(palette.tertiary)
                }
            }
            .buttonStyle(QuietPill(palette: palette))
            .keyboardShortcut("q")
            .accessibilityLabel("Quit AI Accounts")
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
    }

    // MARK: Actions

    private func open(_ account: Account) {
        window.close()
        model.open(account)
    }

    private func showApp() {
        window.close()
        Reach.showApp()
        openWindow(id: "main")
    }

    private func add() {
        showApp()
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            NotificationCenter.default.post(name: .addAccount, object: nil)
        }
    }

    private func handle(_ key: PanelKey) -> Bool {
        let all = groups.flatMap(\.accounts)
        switch key {
        case .up, .down:
            guard !all.isEmpty else { return true }
            let step = key == .down ? 1 : -1
            let i = all.firstIndex { $0.id == selection } ?? (step == 1 ? -1 : all.count)
            selection = all[min(max(i + step, 0), all.count - 1)].id
        case .open:
            guard let account = all.first(where: { $0.id == selection }) else { return false }
            open(account)
        case .cancel:
            window.close()
        }
        return true
    }
}

/// One account in the panel: its badged icon, its name, a glowing dot while it's
/// open, and on hover what a click does.
private struct AccountMenuRow: View {
    @EnvironmentObject var model: Model
    let account: Account
    let palette: Palette
    let selected: Bool
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        let open = Reach.isOpen(account)
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: account.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 30, height: 30)
                    .shadow(color: .black.opacity(palette.dark ? 0.3 : 0.15), radius: 2.5, y: 1)
                Text(account.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                if open {
                    Circle()
                        .fill(palette.dot)
                        .frame(width: 7, height: 7)
                        .shadow(color: palette.dot.opacity(0.8), radius: 3.5)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 6)
                Text(open ? "Show" : "Open")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.pill))
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? palette.hover : .clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(selected ? palette.hoverEdge : .clear, lineWidth: 1)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.1), value: selected)
        .accessibilityLabel("\(account.provider.name) \(account.title)")
        .accessibilityValue(open ? "Open" : "Closed")
        .accessibilityHint(open ? "Brings it forward" : "Opens it")
    }
}

/// A round, quiet button for a symbol: the panel's + and gear.
private struct IconButton: View {
    let symbol: String
    let palette: Palette
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? palette.ink : palette.secondary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(hovering ? palette.hover : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Text buttons that stay out of the way until hovered.
private struct QuietPill: ButtonStyle {
    let palette: Palette
    var prominent = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? (palette.dark ? Theme.plum : .white) : hovering ? palette.ink : palette.secondary)
            .padding(.horizontal, prominent ? 16 : 9)
            .padding(.vertical, prominent ? 6 : 5)
            .background {
                if prominent {
                    Capsule().fill(palette.dark ? AnyShapeStyle(Color.white) : AnyShapeStyle(Theme.indigo))
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(hovering || configuration.isPressed ? palette.hover : .clear)
                }
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// The panel's own window, for the keys and for closing it after a pick.
@MainActor
private final class WindowBox: ObservableObject {
    weak var window: NSWindow? {
        didSet { install() }
    }
    var keys: ((PanelKey) -> Bool)?
    private var monitor: Any?

    func close() { window?.close() }

    private func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window, window.isVisible,
                  let key = PanelKey(event), self.keys?(key) == true else { return event }
            return nil
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

private struct WindowReader: NSViewRepresentable {
    let box: WindowBox
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { box.window = view.window }
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {
        if box.window == nil { DispatchQueue.main.async { box.window = view.window } }
    }
}
