import SwiftUI

/// A search-as-you-type panel for every account, on a global shortcut (⌥Space
/// unless changed in Settings). Type part of an account's or app's name, move
/// with the arrow keys, Return opens, Escape closes. It looks like the link picker.
@MainActor
enum QuickSwitcher {
    private static var panel: KeyPanel?
    private static var hotKey: HotKey?
    private static var registered: Shortcut?
    /// While Settings is recording a new shortcut, the old one lets keys through.
    static var paused = false {
        didSet { syncHotKey() }
    }
    /// True when macOS wouldn't register the shortcut: another app holds it.
    private(set) static var taken = false

    static var isOn: Bool { Reach.setting(Reach.Key.quickSwitcher) }

    static var shortcut: Shortcut {
        get {
            UserDefaults.standard.data(forKey: Reach.Key.quickSwitcherShortcut)
                .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .default
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Reach.Key.quickSwitcherShortcut) }
    }

    /// Registers the shortcut, or lets it go, to match the settings. Never in a
    /// throwaway home: a demo mustn't take a shortcut from the Mac's own user.
    static func syncHotKey() {
        let wanted = isOn && !paused && !Paths.isThrowawayHome ? shortcut : nil
        guard wanted != registered || (wanted != nil && hotKey == nil && !taken) else { return }
        hotKey?.unregister()
        hotKey = nil
        registered = wanted
        taken = false
        guard let wanted else { return }
        hotKey = HotKey(wanted) { toggle() }
        taken = hotKey == nil
    }

    static func toggle() {
        if let panel, panel.isVisible { panel.close() } else { show() }
    }

    static func show(query: String = "") {
        guard let model = Reach.model else { return }
        panel?.close()
        let state = SwitcherState(query: query)
        let panel = KeyPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        let close: () -> Void = { [weak panel] in panel?.close() }
        let view = SwitcherView(state: state, close: close, fit: { [weak panel] in panel?.fitContent() })
            .environmentObject(model)
        let host = NSHostingView(rootView: view)
        // The search field sits at the very top; the hidden title bar takes no room.
        host.safeAreaRegions = []
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.closesOnResignKey = true
        panel.keys = { key in state.handle(key, model: model, close: close) }
        // Where Spotlight sits: centred, a little above the middle of the screen
        // with the pointer.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.minY + area.height * 0.62 - size.height / 2))
        } else {
            panel.center()
        }
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }
}

/// A panel that takes the keyboard without bringing the app (and its main window)
/// forward, like Spotlight's. It hands arrow keys, Return and Escape to `keys`.
final class KeyPanel: NSPanel {
    var keys: ((PanelKey) -> Bool)?
    var closesOnResignKey = false

    override var canBecomeKey: Bool { true }

    /// Grows or shrinks to fit what it shows, keeping its top edge where it is.
    func fitContent() {
        guard let height = contentView?.fittingSize.height else { return }
        var frame = self.frame
        let top = frame.maxY
        frame.size.height = frameRect(forContentRect: NSRect(origin: .zero, size: NSSize(width: frame.width, height: height))).height
        frame.origin.y = top - frame.size.height
        setFrame(frame, display: true)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let key = PanelKey(event), keys?(key) == true { return }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        if closesOnResignKey { close() }
    }
}

/// The keys that move through a list of accounts.
enum PanelKey {
    case up, down, open, cancel

    init?(_ event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return nil }
        switch Int(event.keyCode) {
        case 126: self = .up
        case 125: self = .down
        case 36, 76: self = .open
        case 53: self = .cancel
        default: return nil
        }
    }
}

/// Ranks names against what's typed: every typed character in order, with more
/// weight for the starts of words and runs of characters, so "nw" finds
/// Northwind and "cl lum" finds Claude Lumen Studio.
enum Fuzzy {
    /// The score of `text` for `query`, or nil when it doesn't match.
    static func score(_ query: String, _ text: String) -> Int? {
        let words = fold(query).split(separator: " ")
        guard !words.isEmpty else { return 0 }
        let hay = Array(fold(text))
        var total = 0
        for word in words {
            guard let s = score(Array(word), in: hay) else { return nil }
            total += s
        }
        return total
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func score(_ needle: [Character], in hay: [Character]) -> Int? {
        var score = 0
        var i = 0
        var last = -2
        for c in needle {
            while i < hay.count, hay[i] != c { i += 1 }
            guard i < hay.count else { return nil }
            let wordStart = i == 0 || !(hay[i - 1].isLetter || hay[i - 1].isNumber)
            score += 1 + (wordStart ? 8 : 0) + (i == last + 1 ? 4 : 0) - min(i - last - 1, 3)
            last = i
            i += 1
        }
        return score
    }

    /// The accounts matching `query`, best first. With nothing typed, open
    /// accounts come first, most recently opened at the top.
    @MainActor
    static func rank(_ accounts: [Account], query: String, model: Model) -> [Account] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            let open = accounts.filter(model.isRunning).sorted {
                (model.running[$0.dataKey]?.launchDate ?? .distantPast) > (model.running[$1.dataKey]?.launchDate ?? .distantPast)
            }
            return open + accounts.filter { !model.isRunning($0) }
        }
        return accounts.enumerated()
            .compactMap { i, account -> (Account, Int, Int)? in
                // The account's own name counts for more than its app's.
                let named = score(q, account.title).map { $0 + 10 }
                guard let s = named ?? score(q, "\(account.title) \(account.provider.name)") else { return nil }
                return (account, s, i)
            }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
            .map(\.0)
    }
}

@MainActor
final class SwitcherState: ObservableObject {
    @Published var query: String
    @Published var selection: Account.ID?
    /// The ranked list, as shown, for the keys.
    var results: [Account] = []

    init(query: String) { self.query = query }

    func handle(_ key: PanelKey, model: Model, close: () -> Void) -> Bool {
        switch key {
        case .up, .down:
            guard !results.isEmpty else { return true }
            let step = key == .down ? 1 : -1
            let i = results.firstIndex { $0.id == selection } ?? -step
            selection = results[min(max(i + step, 0), results.count - 1)].id
        case .open:
            guard let account = results.first(where: { $0.id == selection }) ?? results.first else { return true }
            close()
            model.open(account)
        case .cancel:
            close()
        }
        return true
    }
}

struct SwitcherView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var state: SwitcherState
    let close: () -> Void
    /// Fits the panel to the list, which grows and shrinks as you type.
    let fit: () -> Void
    @FocusState private var focused: Bool

    private static let rowHeight: CGFloat = 52
    private static let rowSpacing: CGFloat = 6

    var body: some View {
        let results = Fuzzy.rank(model.accounts, query: state.query, model: model)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .accessibilityHidden(true)
                TextField("Open an account", text: $state.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)
                    .focused($focused)
                    .accessibilityLabel("Search accounts")
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 14)

            Rectangle().fill(.white.opacity(0.1)).frame(height: 1)

            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: Self.rowSpacing) {
                        ForEach(results) { account in
                            row(account).id(account.id)
                        }
                    }
                    .padding(10)
                }
                .scrollIndicators(.never)
                .frame(maxWidth: .infinity)
                .overlay {
                    if results.isEmpty {
                        Text("No accounts match")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .onChange(of: state.selection) { _, id in
                    guard let id else { return }
                    scroller.scrollTo(id)
                }
            }
            .frame(height: Self.listHeight(rows: min(max(results.count, 1), 6)))

            HStack(spacing: 14) {
                hint("↑↓", "Move")
                hint("↩", "Open")
                hint("esc", "Close")
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(.black.opacity(0.12))
            .accessibilityHidden(true)
        }
        .frame(width: 480)
        .background(Backdrop())
        .environment(\.colorScheme, .dark)
        .onAppear {
            focused = true
            sync(results)
        }
        .onChange(of: state.query) { sync(Fuzzy.rank(model.accounts, query: state.query, model: model)) }
    }

    private static func listHeight(rows: Int) -> CGFloat {
        CGFloat(rows) * rowHeight + CGFloat(rows - 1) * rowSpacing + 20
    }

    /// Keeps the keys' list current, the selection on the best match, and the
    /// panel the size of the list.
    private func sync(_ results: [Account]) {
        let resized = state.results.count != results.count
        state.results = results
        state.selection = results.first?.id
        if resized { DispatchQueue.main.async(execute: fit) }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white.opacity(0.12)))
            Text(label).font(.system(size: 11))
        }
        .foregroundStyle(.white.opacity(0.5))
    }

    private func row(_ account: Account) -> some View {
        let open = Reach.isOpen(account)
        let selected = state.selection == account.id
        return Button {
            close()
            model.open(account)
        } label: {
            HStack(spacing: 12) {
                Image(nsImage: account.icon).resizable().interpolation(.high).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        if open { StatusDot(on: true) }
                        Text(open ? "\(account.provider.name) · Open" : account.provider.name)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                Spacer()
                if selected {
                    Text(open ? "Show ↩" : "Open ↩")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: Self.rowHeight)
            .glass(radius: 12, highlighted: selected)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(selected ? 0.45 : 0), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { state.selection = account.id } }
        .accessibilityLabel("\(account.provider.name) \(account.title), \(open ? "open" : "closed")")
    }
}
