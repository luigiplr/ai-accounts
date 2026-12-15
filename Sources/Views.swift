import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: Model
    @AppStorage("onboarded") private var onboarded = false
    @State private var adding = false
    @State private var editing: Account?

    var body: some View {
        if onboarded {
            main
        } else {
            OnboardingView { withAnimation { onboarded = true } }
        }
    }

    private var main: some View {
        Group {
            if model.claudeInstalled {
                list
            } else {
                missingClaude
            }
        }
        .frame(minWidth: 420, idealWidth: 440, minHeight: 360, idealHeight: 440)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Label("Add Account", systemImage: "plus") }
                    .help("Add an account")
                    .disabled(!model.claudeInstalled)
            }
        }
        .sheet(isPresented: $adding) { LogoSheet(account: nil) }
        .sheet(item: $editing) { LogoSheet(account: $0) }
        .alert("Something went wrong", isPresented: .init(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: {
            Text(model.error ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.load()
        }
    }

    private var list: some View {
        Form {
            Section {
                ForEach(model.accounts) { account in
                    AccountRow(account: account, running: model.isRunning(account), editLogo: { editing = account })
                }
            } footer: {
                Text("Each account keeps its own sign-in and data, and they can all be open at once.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Dock") {
                Toggle("Keep accounts in the Dock", isOn: .init(get: { model.inDock }, set: { model.setInDock($0) }))
                Toggle("Show the folder next to Downloads", isOn: .init(get: { model.folderInDock }, set: { model.setFolderInDock($0) }))
            }
        }
        .formStyle(.grouped)
    }

    private var missingClaude: some View {
        ContentUnavailableView {
            Label("Claude Desktop isn't installed", systemImage: "arrow.down.app")
        } description: {
            Text("Install it, then come back here.")
        } actions: {
            Link("Get Claude Desktop", destination: URL(string: "https://claude.ai/download")!)
                .buttonStyle(.borderedProminent)
            Button("Check Again") { model.load() }
        }
    }
}

struct AccountRow: View {
    @EnvironmentObject var model: Model
    let account: Account
    let running: Bool
    let editLogo: () -> Void
    @State private var confirmingRemove = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: account.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.headline)
                HStack(spacing: 5) {
                    Circle()
                        .fill(running ? Color.green : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                    Text(running ? "Open" : "Closed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(running ? "Show" : "Open") { model.open(account) }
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
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.open(account) }
        .confirmationDialog("Remove \(account.name)?", isPresented: $confirmingRemove) {
            Button("Remove") { model.remove(account, deleteData: false) }
            Button("Remove and Move Data to Trash", role: .destructive) { model.remove(account, deleteData: true) }
        } message: {
            Text("Its launcher and Dock icon go away. Keep the data to add it back later with the same name, still signed in.")
        }
    }
}

/// Adds an account, or changes an account's logo when `account` is set.
struct LogoSheet: View {
    @EnvironmentObject var model: Model
    @Environment(\.dismiss) private var dismiss
    let account: Account?

    @State private var name = ""
    @State private var website = ""
    @State private var logo: NSImage?
    @State private var preview: NSImage?
    @State private var fetching = false
    @State private var fetchError: String?
    @State private var dropTargeted = false
    @FocusState private var nameFocused: Bool

    private var nameProblem: String? { account == nil ? model.problem(with: name) : nil }
    private var canSave: Bool { logo != nil && nameProblem == nil }

    var body: some View {
        VStack(spacing: 18) {
            badge
            Form {
                if account == nil {
                    TextField("Name", text: $name, prompt: Text("Work"))
                        .focused($nameFocused)
                }
                LabeledContent("Logo") {
                    HStack {
                        TextField("Website", text: $website, prompt: Text("company.com"))
                            .labelsHidden()
                            .onSubmit(fetch)
                        Button(action: fetch) {
                            if fetching { ProgressView().controlSize(.small) } else { Text("Get") }
                        }
                        .disabled(website.trimmingCharacters(in: .whitespaces).isEmpty || fetching)
                        Button("Choose…", action: choose)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: account == nil ? 110 : 70)

            Group {
                if let fetchError {
                    Text(fetchError).foregroundStyle(.red)
                } else if let problem = nameProblem, !problem.isEmpty {
                    Text(problem).foregroundStyle(.red)
                } else if account == nil {
                    Text("Sign in to it with your other Claude windows closed.").foregroundStyle(.secondary)
                } else {
                    Text(" ")
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(account == nil ? "Add" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            render()
            nameFocused = true
        }
        .onPasteCommand(of: [.image, .png, .tiff, .fileURL]) { _ in
            if let image = NSImage(pasteboard: .general) { set(image) }
        }
    }

    private var badge: some View {
        ZStack {
            if let preview {
                Image(nsImage: preview)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 128, height: 128)
            }
        }
        .frame(width: 148, height: 148)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(dropTargeted ? Color.accentColor : .clear, lineWidth: 2)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.quaternary.opacity(dropTargeted ? 1 : 0.5)))
        }
        .overlay(alignment: .bottom) {
            if logo == nil {
                Text("Drop or paste a logo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .offset(y: 22)
            }
        }
        .padding(.bottom, logo == nil ? 18 : 0)
        .onDrop(of: [.image, .fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first(where: { $0.canLoadObject(ofClass: NSImage.self) }) else { return false }
            _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
                guard let image = object as? NSImage else { return }
                DispatchQueue.main.async { set(image) }
            }
            return true
        }
        .accessibilityLabel("Icon preview")
    }

    private func set(_ image: NSImage) {
        logo = image
        fetchError = nil
        render()
    }

    private func render() {
        let source = logo ?? account.flatMap { NSImage(contentsOf: $0.launcher.appending(path: "Contents/Resources/Logo.png")) }
        if let cg = BadgeIcon.render(logo: source) {
            preview = NSImage(cgImage: cg, size: NSSize(width: 128, height: 128))
        }
    }

    private func fetch() {
        let site = website
        fetching = true
        fetchError = nil
        Task {
            do { set(try await LogoFetcher.fetch(site)) } catch { fetchError = error.localizedDescription }
            fetching = false
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) else { return }
        set(image)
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
