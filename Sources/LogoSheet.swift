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
    /// The app to add for, when the sheet was opened from that app's row.
    var provider: Provider? = nil

    @State private var providers: [Provider] = []
    @State private var name = ""
    @State private var website = ""
    @State private var found: [NSImage] = []
    @State private var custom: NSImage?
    @State private var choice: LogoChoice?
    @State private var previews: [NSImage] = []
    @State private var searching = false
    @State private var searchedSite: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var dropTargeted = false
    @State private var explaining: Provider?
    /// The edited account's logo as it was, to tell whether it changed.
    @State private var savedLogo: NSImage?
    @FocusState private var nameFocused: Bool

    private var accountName: String { name.trimmingCharacters(in: .whitespaces) }
    private var guess: String? { LogoFetcher.guessSite(for: accountName) }
    private var site: String? {
        let w = website.trimmingCharacters(in: .whitespaces)
        return w.isEmpty ? guess : w
    }
    private var nameProblem: String? {
        if let account { return model.problem(with: name, for: [account.provider], renaming: account) }
        return model.problem(with: name, for: providers)
    }
    private var canSave: Bool {
        // Editing with nothing picked keeps the icon an account made by hand came with.
        (logo != nil || choice == .plain || (account != nil && choice == nil)) && nameProblem == nil && (account != nil || !providers.isEmpty)
    }
    private var shownProviders: [Provider] { account.map { [$0.provider] } ?? providers }

    private var logo: NSImage? {
        switch choice {
        case .found(let i): found.indices.contains(i) ? found[i] : nil
        case .placeholder(let p): p.image(name: accountName)
        case .custom: custom
        case .plain, nil: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            logos.padding(.top, 20)
            message.padding(.top, 12)
            buttons.padding(.top, 18)
        }
        .padding(24)
        .frame(width: 580)
        .background(Backdrop())
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted, perform: drop)
        .onPasteCommand(of: [.image, .png, .tiff, .fileURL]) { _ in
            if let image = NSImage(pasteboard: .general) { useCustom(image) }
        }
        .onAppear {
            providers = provider.map { [$0] } ?? (model.ready.isEmpty ? [] : [model.ready[0]])
            if let account {
                // As it is now: its name, website and logo (the first account may have none).
                name = account.title
                website = account.website ?? ""
                savedLogo = account.logo
                custom = savedLogo
                choice = savedLogo != nil ? .custom : account.isPersonal ? .plain : nil
                nameFocused = true
                // The first account's name is rarely a company's: look only at a site given.
                if !account.isPersonal || account.website != nil { search() }
                render()
                return
            }
            // scripts/screenshots.sh fills the sheet in without touching the network.
            if let demo = UserDefaults.standard.string(forKey: "ScreenshotName") {
                name = demo
                if let path = UserDefaults.standard.string(forKey: "ScreenshotLogo"), let image = NSImage(contentsOfFile: path) {
                    custom = image
                }
                choice = custom == nil ? .placeholder(.initials(0)) : .custom
                render()
                return
            }
            nameFocused = true
            render()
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
                if account == nil { providerChips }
                GlassField(icon: "person.crop.square", prompt: "Name, like Work or a company", text: $name)
                    .focused($nameFocused)
                GlassField(icon: "globe", prompt: guess.map { "Website · \($0)" } ?? "Website", text: $website)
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
                if searching {
                    ProgressView().controlSize(.mini)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    // The first account can go without a logo: it's then the app itself.
                    if let account, account.isPersonal {
                        tile(selected: choice == .plain, help: "No logo") {
                            Image(nsImage: account.provider.icon).resizable().interpolation(.high).scaledToFit().padding(5)
                        } action: { choice = .plain }
                    }
                    ForEach(found.indices, id: \.self) { i in
                        tile(selected: choice == .found(i), help: "From \(searchedSite ?? "the website")") {
                            Image(nsImage: found[i]).resizable().interpolation(.high).scaledToFit().padding(7)
                        } action: { choice = .found(i) }
                    }
                    if searching && found.isEmpty {
                        ForEach(0..<2, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(.white.opacity(0.06))
                                .frame(width: tileSize, height: tileSize)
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
                .animation(.snappy(duration: 0.25), value: found.count)
                .animation(.snappy(duration: 0.25), value: accountName.isEmpty)
            }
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

    @ViewBuilder private var message: some View {
        Group {
            if let problem = nameProblem, !problem.isEmpty {
                Text(problem).foregroundStyle(Color(red: 1, green: 0.62, blue: 0.56))
            } else if let searchedSite, found.isEmpty, !searching {
                Text("Nothing found on \(searchedSite). Try another site, or drop an image here.")
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                Text("Or drop or paste an image.")
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .font(.system(size: 12))
        .frame(minHeight: 16, alignment: .leading)
    }

    private var buttons: some View {
        HStack {
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(PillButtonStyle(large: true))
                .keyboardShortcut(.cancelAction)
            Button(addTitle, action: save)
                .buttonStyle(PillButtonStyle(prominent: true, large: true))
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
    }

    private var addTitle: String {
        guard account == nil else { return "Save" }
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
        // Nothing picked yet on an account that has no saved logo (one made by hand):
        // its own icon. Without a logo, the plain app.
        if choice == nil, let account { previews = [account.icon]; return }
        let source = logo
        let bases = shownProviders.isEmpty ? [BadgeIcon.neutralTile] : shownProviders.prefix(2).map(\.icon)
        previews = bases.compactMap { base in
            BadgeIcon.render(logo: source, base: base).map { NSImage(cgImage: $0, size: NSSize(width: 112, height: 112)) }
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
        guard let site, site != searchedSite || found.isEmpty else { return }
        searching = true
        let results = (try? await LogoFetcher.candidates(site)) ?? []
        guard !Task.isCancelled else { return }
        withAnimation(.snappy) {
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
        if model.add(name: name, providers: providers, logo: logo, website: website.trimmingCharacters(in: .whitespaces)) {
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
