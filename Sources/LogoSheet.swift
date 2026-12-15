import SwiftUI
import UniformTypeIdentifiers

/// Adds an account, or changes an account's logo when `account` is set.
///
/// Typing a name looks up logos on the matching website by itself (or the site
/// typed below it), and initials in a few colours are always there as a fallback.
/// An image can also be chosen, dropped anywhere on the sheet, or pasted.
struct LogoSheet: View {
    @EnvironmentObject var model: Model
    @Environment(\.dismiss) private var dismiss
    let account: Account?

    @State private var name = ""
    @State private var website = ""
    @State private var found: [NSImage] = []
    @State private var custom: NSImage?
    @State private var choice: LogoChoice?
    @State private var preview: NSImage?
    @State private var searching = false
    @State private var searchedSite: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var dropTargeted = false
    @FocusState private var nameFocused: Bool

    private var accountName: String { account?.name ?? name.trimmingCharacters(in: .whitespaces) }
    private var guess: String? { LogoFetcher.guessSite(for: accountName) }
    private var site: String? {
        let w = website.trimmingCharacters(in: .whitespaces)
        return w.isEmpty ? guess : w
    }
    private var nameProblem: String? { account == nil ? model.problem(with: name) : nil }
    private var canSave: Bool { logo != nil && nameProblem == nil }

    private var logo: NSImage? {
        switch choice {
        case .found(let i): found.indices.contains(i) ? found[i] : nil
        case .monogram(let c): Monogram.image(accountName, color: Monogram.colors[c])
        case .custom: custom
        case nil: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            logos.padding(.top, 22)
            message.padding(.top, 14)
            buttons.padding(.top, 18)
        }
        .padding(24)
        .frame(width: 560)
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
            // scripts/screenshots.sh fills the sheet in without touching the network.
            if let demo = UserDefaults.standard.string(forKey: "ScreenshotName") {
                name = demo
                if let path = UserDefaults.standard.string(forKey: "ScreenshotLogo"), let image = NSImage(contentsOfFile: path) {
                    custom = image
                }
                choice = custom == nil ? .monogram(0) : .custom
                render()
                return
            }
            if account == nil { nameFocused = true } else { search() }
            render()
        }
        .onChange(of: name) {
            guard UserDefaults.standard.string(forKey: "ScreenshotName") == nil else { return }
            // A name typed by itself picks initials until a logo turns up.
            if choice == nil || choice?.isMonogram == true { choice = accountName.isEmpty ? nil : .monogram(choice?.monogramIndex ?? 0) }
            scheduleSearch()
            render()
        }
        .onChange(of: choice) { render() }
        .onDisappear { searchTask?.cancel() }
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .center, spacing: 20) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.clay.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 80))
                    .frame(width: 160, height: 160)
                    .blur(radius: 10)
                if let preview {
                    Image(nsImage: preview)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 112, height: 112)
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                        .id(preview)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .frame(width: 124, height: 124)
            .animation(.snappy(duration: 0.25), value: preview)

            VStack(alignment: .leading, spacing: 10) {
                Text(account == nil ? "New account" : "Change logo")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                if let account {
                    Text(account.name)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.65))
                } else {
                    field(icon: "person.crop.square", prompt: "Name, like Work or a company", text: $name)
                        .focused($nameFocused)
                }
                field(icon: "globe", prompt: guess.map { "Website · \($0)" } ?? "Website", text: $website)
                    .onSubmit(search)
                    .onChange(of: website) { scheduleSearch() }
            }
        }
    }

    private var logos: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Logo")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .textCase(.uppercase)
                    .tracking(0.6)
                if searching {
                    ProgressView().controlSize(.mini).padding(.leading, 2)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(found.indices, id: \.self) { i in
                        tile(selected: choice == .found(i), help: "From \(searchedSite ?? "the website")") {
                            Image(nsImage: found[i]).resizable().interpolation(.high).scaledToFit().padding(8)
                        } action: { choice = .found(i) }
                    }
                    if searching && found.isEmpty {
                        ForEach(0..<2, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(.white.opacity(0.06))
                                .frame(width: 60, height: 60)
                        }
                    }
                    if let custom {
                        tile(selected: choice == .custom, help: "Your image") {
                            Image(nsImage: custom).resizable().interpolation(.high).scaledToFit().padding(8)
                        } action: { choice = .custom }
                    }
                    if !accountName.isEmpty {
                        ForEach(Monogram.colors.indices, id: \.self) { c in
                            tile(selected: choice == .monogram(c), help: "Initials") {
                                Text(Monogram.initials(accountName))
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background(Color(nsColor: Monogram.colors[c]))
                            } action: { choice = .monogram(c) }
                        }
                    }
                    tile(selected: false, help: "Choose an image") {
                        VStack(spacing: 3) {
                            Image(systemName: "photo.badge.plus").font(.system(size: 17))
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
            }
            .scrollIndicators(.never)
            .padding(.horizontal, -9)
        }
    }

    @ViewBuilder private var message: some View {
        Group {
            if let problem = nameProblem, !problem.isEmpty {
                Text(problem).foregroundStyle(Color(red: 1, green: 0.6, blue: 0.55))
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
            Button(account == nil ? "Add Account" : "Save", action: save)
                .buttonStyle(PillButtonStyle(prominent: true, large: true))
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
        }
    }

    private func field(icon: String, prompt: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.5))
                .frame(width: 16)
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glass(radius: 10)
        .frame(maxWidth: .infinity)
    }

    private func tile<Content: View>(selected: Bool, help: String, @ViewBuilder content: () -> Content,
                                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            content()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .glass(radius: 14, highlighted: selected)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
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
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: Actions

    private func render() {
        let source = logo ?? account.flatMap { NSImage(contentsOf: $0.launcher.appending(path: "Contents/Resources/Logo.png")) }
        if source == nil, let account { preview = account.icon; return }
        if let cg = BadgeIcon.render(logo: source) {
            preview = NSImage(cgImage: cg, size: NSSize(width: 112, height: 112))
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
            if !results.isEmpty, choice == nil || choice?.isMonogram == true { choice = .found(0) }
            if results.isEmpty, case .found = choice { choice = accountName.isEmpty ? nil : .monogram(0) }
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
        guard let logo else { return }
        if let account {
            model.changeLogo(account, to: logo)
            dismiss()
        } else if model.add(name: name, logo: logo) {
            dismiss()
        }
    }
}

private enum LogoChoice: Hashable {
    case found(Int), monogram(Int), custom

    var isMonogram: Bool { if case .monogram = self { true } else { false } }
    var monogramIndex: Int? { if case .monogram(let i) = self { i } else { nil } }
}
