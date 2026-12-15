import SwiftUI
import UniformTypeIdentifiers

/// Adds an account, for one app or several at once, or edits one when `account` is
/// set: its name, logo and website. Its app can't change, so editing leaves the app
/// choice out; the preview shows which app it is.
///
/// Typing a name looks up logos on the matching website by itself (or the site
/// typed below it); initials in a few styles and a few symbols are always there as
/// a fallback. An image can also be chosen, dropped anywhere on the sheet, or pasted.
struct LogoSheet: View {
    @EnvironmentObject var model: Model
    @Environment(\.dismiss) private var dismiss
    let account: Account?
    /// Whether adding goes on to the Dock step when an option is off. Setup has a
    /// Dock step of its own.
    let offersDock: Bool

    // Everything the sheet shows first is set here, not on appear, so it opens in
    // its final layout and stays put.
    @State private var providers: [Provider]
    @State private var name: String
    @State private var website: String
    @State private var found: [NSImage] = []
    @State private var custom: NSImage?
    @State private var choice: LogoChoice?
    @State private var previews: [NSImage]
    @State private var searching = false
    @State private var searchedSite: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var dropTargeted = false
    @State private var explaining: Provider?
    /// The edited account's logo as it was, to tell whether it changed.
    @State private var savedLogo: NSImage?
    /// 0 the account, 1 the Dock (after adding).
    @State private var step = 0
    /// The keys of the accounts this sheet added, one per app. Back from the Dock
    /// step shows them again, and saving then edits them instead of adding more.
    @State private var addedKey: String?
    @FocusState private var nameFocused: Bool

    /// `provider`: the app to add for, when the sheet was opened from its card.
    init(account: Account?, provider: Provider? = nil, offersDock: Bool = true) {
        self.account = account
        self.offersDock = offersDock
        var providers = provider.map { [$0] } ?? Provider.all.first { $0.isAvailable && $0.isInstalled }.map { [$0] } ?? []
        var name = "", website = "", custom: NSImage?, choice: LogoChoice?, saved: NSImage?
        if let account {
            // As it is now: its name, website and logo (the first account may have none).
            providers = [account.provider]
            name = account.title
            website = account.website ?? ""
            saved = account.logo
            custom = saved
            choice = saved != nil ? .custom : account.isPersonal ? .plain : nil
        } else if let demo = UserDefaults.standard.string(forKey: "ScreenshotName") {
            // scripts/screenshots.sh fills the sheet in without touching the network.
            name = demo
            custom = UserDefaults.standard.string(forKey: "ScreenshotLogo").flatMap(NSImage.init(contentsOfFile:))
            choice = custom == nil ? .placeholder(.initials(0)) : .custom
        }
        _providers = State(initialValue: providers)
        _name = State(initialValue: name)
        _website = State(initialValue: website)
        _custom = State(initialValue: custom)
        _choice = State(initialValue: choice)
        _savedLogo = State(initialValue: saved)
        let logo = Self.logo(for: choice, found: [], custom: custom, name: name)
        _previews = State(initialValue: Self.previews(logo: logo, choice: choice, account: account, providers: providers))
    }

    private var accountName: String { name.trimmingCharacters(in: .whitespaces) }
    /// Where to look for a logo: the website typed, or one guessed from a company's
    /// name. The guess is only for the search, never shown.
    private var site: String? {
        let w = website.trimmingCharacters(in: .whitespaces)
        if !w.isEmpty { return w }
        return Self.generic.contains(accountName.lowercased()) ? nil : LogoFetcher.guessSite(for: accountName)
    }
    /// Names that aren't companies, so there's no website to guess.
    private static let generic: Set<String> = ["personal", "work", "home", "side project", "school", "family", "main", "default", "me", "test"]
    private var nameProblem: String? {
        if let account { return model.problem(with: name, for: [account.provider], renaming: account) }
        if addedKey != nil {
            return providers.lazy.compactMap { p in model.problem(with: name, for: [p], renaming: added.first { $0.provider == p }) }.first
        }
        return model.problem(with: name, for: providers)
    }
    /// The accounts this sheet added, after Back from the Dock step.
    private var added: [Account] {
        guard let addedKey else { return [] }
        return model.accounts.filter { $0.key == addedKey && providers.contains($0.provider) }
    }
    private var canSave: Bool {
        // Editing with nothing picked keeps the icon an account made by hand came with.
        (logo != nil || choice == .plain || (account != nil && choice == nil)) && nameProblem == nil && (account != nil || !providers.isEmpty)
    }
    private var shownProviders: [Provider] { account.map { [$0.provider] } ?? providers }

    private var logo: NSImage? { Self.logo(for: choice, found: found, custom: custom, name: accountName) }

    private static func logo(for choice: LogoChoice?, found: [NSImage], custom: NSImage?, name: String) -> NSImage? {
        switch choice {
        case .found(let i): found.indices.contains(i) ? found[i] : nil
        case .placeholder(let p): p.image(name: name.trimmingCharacters(in: .whitespaces))
        case .custom: custom
        case .plain, nil: nil
        }
    }

    /// The pages are laid out together, both always measured, so the sheet keeps one
    /// height and the pages only slide; the footer below them never moves. The Dock
    /// page is there only when adding can lead to it.
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                form
                    .offset(x: step == 0 ? 0 : -Self.width)
                    .opacity(step == 0 ? 1 : 0)
                    .disabled(step != 0)
                    .accessibilityHidden(step != 0)
                if hasDockPage {
                    DockStep()
                        .offset(x: step == 1 ? 0 : Self.width)
                        .opacity(step == 1 ? 1 : 0)
                        .disabled(step != 1)
                        .accessibilityHidden(step != 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            footer.padding(.top, 20)
        }
        .padding(24)
        .frame(width: Self.width)
        .clipped()
        .background(Backdrop())
        .environment(\.colorScheme, .dark)
        .onExitCommand { dismiss() }
    }

    private static let width: CGFloat = 580
    private var hasDockPage: Bool { offersDock && account == nil }

    /// Back on the left; Cancel and the main action on the right, in the same place
    /// on every page.
    private var footer: some View {
        HStack(spacing: 8) {
            if hasDockPage {
                Button("Back") { withAnimation(.snappy(duration: 0.35)) { step = 0 } }
                    .buttonStyle(PillButtonStyle(large: true))
                    .opacity(step == 1 ? 1 : 0)
                    .disabled(step != 1)
            }
            Spacer()
            if step == 0 {
                Button("Cancel") { dismiss() }
                    .buttonStyle(PillButtonStyle(large: true))
                    .keyboardShortcut(.cancelAction)
                Button(addTitle, action: save)
                    .buttonStyle(PillButtonStyle(prominent: true, large: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            } else {
                // The account is added by now, so this only closes.
                Button("Done") { dismiss() }
                    .buttonStyle(PillButtonStyle(prominent: true, large: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            logos.padding(.top, 20)
            message.padding(.top, 12)
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted, perform: drop)
        .onPasteCommand(of: [.image, .png, .tiff, .fileURL]) { _ in
            if let image = NSImage(pasteboard: .general) { useCustom(image) }
        }
        .onAppear {
            // Adding starts in the name field. Editing starts with nothing focused, and
            // looks for logos only when asked (a website typed, or the name changed).
            if account == nil, UserDefaults.standard.string(forKey: "ScreenshotName") == nil {
                nameFocused = true
            } else {
                DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
            }
        }
        .onChange(of: name) {
            guard UserDefaults.standard.string(forKey: "ScreenshotName") == nil else { return }
            // A name typed by itself picks initials until a logo turns up. An account
            // being edited keeps its icon unless initials were picked.
            if (choice == nil && account == nil) || choice?.isInitials == true { choice = accountName.isEmpty ? nil : .placeholder(choice?.initials ?? .initials(0)) }
            scheduleSearch()
            render()
        }
        .onChange(of: choice) { render() }
        .onChange(of: providers) { render() }
        .onDisappear { searchTask?.cancel() }
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .top, spacing: 22) {
            preview
            VStack(alignment: .leading, spacing: 10) {
                Text(account == nil ? "New account" : "Edit account")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                if account == nil { providerChips.disabled(addedKey != nil) }
                GlassField(icon: "person.crop.square", prompt: "Name, like Work or a company", text: $name)
                    .focused($nameFocused)
                GlassField(icon: "globe", prompt: "Website (optional)", text: $website)
                    .onSubmit(search)
                    .onChange(of: website) { scheduleSearch() }
            }
        }
    }

    /// The icon as it will look, one per app when adding for more than one.
    private var preview: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.clay.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 80))
                .frame(width: 160, height: 160)
                .blur(radius: 10)
            ForEach(Array(previews.enumerated().reversed()), id: \.offset) { i, image in
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: i == 0 ? 112 : 84, height: i == 0 ? 112 : 84)
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                    .offset(x: previews.count > 1 ? (i == 0 ? -10 : 26) : 0, y: i == 0 ? 0 : -18)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .frame(width: 124, height: 124)
        .padding(.top, 8)
        .animation(.snappy(duration: 0.25), value: previews.count)
        .accessibilityHidden(true)
    }

    /// Which apps to add the account for. Several can be on; an app that can't keep
    /// accounts apart shows why instead.
    private var providerChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(Provider.all) { provider in
                    ProviderChip(provider: provider, selected: providers.contains(provider),
                                 ready: model.ready.contains(provider)) {
                        toggle(provider)
                    }
                }
            }
            if let explaining {
                Text(explaining.unavailableReason ?? "\(explaining.name) isn't installed.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.2), value: explaining)
    }

    private func toggle(_ provider: Provider) {
        guard model.ready.contains(provider) else {
            explaining = explaining == provider ? nil : provider
            return
        }
        explaining = nil
        if let i = providers.firstIndex(of: provider) {
            if providers.count > 1 { providers.remove(at: i) }
        } else {
            providers = Provider.all.filter { providers.contains($0) || $0 == provider }
        }
    }

    private var logos: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Logo")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .textCase(.uppercase)
                    .tracking(0.6)
                ProgressView().controlSize(.mini)
                    .opacity(searching ? 1 : 0)
            }
            .frame(height: 16)
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    // The first account can go without a logo: it's then the app itself.
                    if let account, account.isPersonal {
                        tile(selected: choice == .plain, help: "No logo") {
                            Image(nsImage: account.provider.icon).resizable().interpolation(.high).scaledToFit().padding(5)
                        } action: { choice = .plain }
                    }
                    // Logos from the website, in slots kept from the moment there's a
                    // site to look at, so tiles crossfade in instead of pushing the row.
                    if hasFoundSlots {
                        ForEach(0..<max(Self.foundSlots, found.count), id: \.self) { i in
                            if found.indices.contains(i) {
                                tile(selected: choice == .found(i), help: "From the website") {
                                    Image(nsImage: found[i]).resizable().interpolation(.high).scaledToFit().padding(7)
                                } action: { choice = .found(i) }
                                .transition(.opacity)
                            } else {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(.white.opacity(searching ? 0.08 : 0.04))
                                    .frame(width: tileSize, height: tileSize)
                                    .transition(.opacity)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    if let custom {
                        tile(selected: choice == .custom, help: custom === savedLogo ? "Current logo" : "Your image") {
                            Image(nsImage: custom).resizable().interpolation(.high).scaledToFit().padding(7)
                        } action: { choice = .custom }
                    }
                    ForEach(Placeholder.all.filter { !accountName.isEmpty || !$0.isInitials }, id: \.self) { p in
                        tile(selected: choice == .placeholder(p), help: p.help) {
                            PlaceholderTile(placeholder: p, name: accountName)
                        } action: { choice = .placeholder(p) }
                    }
                    tile(selected: false, help: "Choose an image") {
                        VStack(spacing: 3) {
                            Image(systemName: "photo.badge.plus").font(.system(size: 16))
                            Text("Choose").font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.8))
                    } action: { chooseFile() }
                }
                // Room for the selected tile's check, which sits over its corner.
                .padding(.top, 9)
                .padding(.bottom, 4)
                .padding(.horizontal, 9)
                .animation(.easeOut(duration: 0.2), value: found.count)
                .animation(.easeOut(duration: 0.2), value: searching)
            }
            .frame(height: tileSize + 13)
            .scrollIndicators(.never)
            // When the row runs past the edge (several logos found), fade it out
            // there rather than cutting a tile in half.
            .mask {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(found.count > 1 ? 0 : 1)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 28)
                }
            }
            .padding(.horizontal, -9)
        }
    }

    private let tileSize: CGFloat = 50
    private static let foundSlots = 2

    /// Whether the row keeps slots for logos from a website: while adding, as soon
    /// as there's a site to look at; while editing, once a search has started.
    private var hasFoundSlots: Bool {
        searching || searchedSite != nil || !found.isEmpty || (account == nil && site != nil)
    }

    /// One line, always there, so the sheet never changes height as it changes.
    @ViewBuilder private var message: some View {
        Group {
            if let problem = nameProblem, !problem.isEmpty {
                Text(problem).foregroundStyle(Color(red: 1, green: 0.62, blue: 0.56))
            } else if searchedSite != nil, found.isEmpty, !searching {
                Text(website.trimmingCharacters(in: .whitespaces).isEmpty
                     ? "No logo found for that name. Try its website, or drop an image here."
                     : "No logo found there. Try another site, or drop an image here.")
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                Text("Or drop or paste an image.")
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .leading)
    }

    private var addTitle: String {
        guard account == nil, addedKey == nil else { return "Save" }
        return providers.count > 1 ? "Add \(providers.count) Accounts" : "Add Account"
    }

    private func tile<Content: View>(selected: Bool, help: String, @ViewBuilder content: () -> Content,
                                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            content()
                .frame(width: tileSize, height: tileSize)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .glass(radius: 13, highlighted: selected)
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(.white, lineWidth: selected ? 2.5 : 0)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 19, height: 19)
                            .background(Circle().fill(Theme.plum))
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                            .offset(x: 7, y: -7)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .scaleEffect(selected ? 1.04 : 1)
                .animation(.snappy(duration: 0.2), value: selected)
        }
        .buttonStyle(TileButtonStyle())
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Actions

    private func render() {
        previews = Self.previews(logo: logo, choice: choice, account: account, providers: shownProviders)
    }

    /// The icon as it will look, for each app (two at most).
    private static func previews(logo: NSImage?, choice: LogoChoice?, account: Account?, providers: [Provider]) -> [NSImage] {
        // Nothing picked yet on an account that has no saved logo (one made by hand):
        // its own icon. Without a logo, the plain app.
        if choice == nil, let account { return [account.icon] }
        let bases = providers.isEmpty ? [BadgeIcon.neutralTile] : providers.prefix(2).map(\.icon)
        return bases.compactMap { base in
            BadgeIcon.render(logo: logo, base: base).map { NSImage(cgImage: $0, size: NSSize(width: 112, height: 112)) }
        }
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            await runSearch()
        }
    }

    private func search() {
        searchTask?.cancel()
        searchTask = Task { await runSearch() }
    }

    private func runSearch() async {
        guard let site else {
            // A name with no website to guess: forget logos from an earlier one.
            withAnimation(.easeOut(duration: 0.2)) {
                if case .found = choice { choice = accountName.isEmpty ? nil : .placeholder(.initials(0)) }
                found = []
                searchedSite = nil
            }
            return
        }
        guard site != searchedSite || found.isEmpty else { return }
        searching = true
        let results = (try? await LogoFetcher.candidates(site)) ?? []
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            found = results
            searchedSite = site
            searching = false
            // A found logo beats initials, but never replaces something picked.
            if !results.isEmpty, choice == nil || choice?.isInitials == true { choice = .found(0) }
            if results.isEmpty, case .found = choice { choice = accountName.isEmpty ? nil : .placeholder(.initials(0)) }
        }
    }

    private func useCustom(_ image: NSImage) {
        withAnimation(.snappy) {
            custom = image
            choice = .custom
        }
        render()
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.canLoadObject(ofClass: NSImage.self) }) else { return false }
        _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
            guard let image = object as? NSImage else { return }
            DispatchQueue.main.async { useCustom(image) }
        }
        return true
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a logo"
        guard panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) else { return }
        useCustom(image)
    }

    private func save() {
        if let account {
            let change: Model.LogoEdit = switch choice {
            case .plain: savedLogo == nil ? .keep : .remove
            case .custom where custom === savedLogo: .keep
            default: logo.map { .set($0) } ?? .keep
            }
            model.edit(account, title: name, logo: change, website: website)
            dismiss()
            return
        }
        guard let logo else { return }
        // With both Dock options on, the new launcher has joined the Dock already.
        let dockDone = model.inDock && model.folderInDock
        if addedKey != nil {
            // Back from the Dock step: change what was added rather than add it again.
            for account in added { model.edit(account, title: name, logo: .set(logo), website: website) }
        } else {
            guard model.add(name: name, providers: providers, logo: logo, website: website.trimmingCharacters(in: .whitespaces)) else { return }
            addedKey = accountName
        }
        if hasDockPage, !dockDone {
            withAnimation(.snappy(duration: 0.35)) { step = 1 }
        } else {
            dismiss()
        }
    }
}

private enum LogoChoice: Hashable {
    /// `plain`: no logo, only for the first account, which is then the app itself.
    case found(Int), placeholder(Placeholder), custom, plain

    var isInitials: Bool { initials != nil }
    var initials: Placeholder? {
        if case .placeholder(let p) = self, p.isInitials { p } else { nil }
    }
}

extension Placeholder {
    var isInitials: Bool { if case .initials = self { true } else { false } }
}

/// A placeholder logo drawn once per name, not on every redraw.
private struct PlaceholderTile: View {
    let placeholder: Placeholder
    let name: String
    var body: some View {
        Image(nsImage: placeholder.image(name: name))
            .resizable()
            .interpolation(.high)
            .id(name)
    }
}

/// An app to add the account for: its own icon and name, ticked when on. One that
/// isn't ready is dimmed, and says why when clicked.
private struct ProviderChip: View {
    let provider: Provider
    let selected: Bool
    let ready: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(nsImage: provider.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)
                    .saturation(ready ? 1 : 0)
                Text(provider.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(ready ? 1 : 0.55))
                Image(systemName: ready ? (selected ? "checkmark.circle.fill" : "circle") : "info.circle")
                    .font(.system(size: 13, weight: .medium))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(selected ? Theme.plum : .white.opacity(0.55), selected ? .white : .clear)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.leading, 6)
            .padding(.trailing, 9)
            .padding(.vertical, 5)
            .background {
                Capsule().fill(.white.opacity(selected ? 0.2 : hovering && ready ? 0.12 : 0.07))
            }
            .overlay {
                Capsule().strokeBorder(.white.opacity(selected ? 0.55 : 0.16), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.snappy(duration: 0.2), value: selected)
        .help(ready ? (selected ? "Adding for \(provider.name)" : "Also add for \(provider.name)")
                    : provider.unavailableReason ?? "\(provider.name) isn't installed.")
        .accessibilityLabel(provider.name)
        .accessibilityValue(ready ? (selected ? "On" : "Off") : provider.unavailableReason ?? "Not installed")
    }
}

/// A logo tile: dims a little while pressed.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
