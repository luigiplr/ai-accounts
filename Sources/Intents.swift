import AppIntents
import AppKit

// Shortcuts, Siri and Spotlight actions. scripts/build.sh runs Xcode's
// appintentsmetadataprocessor over these to make Metadata.appintents, which is
// how the system finds them; built with only the Command Line Tools, the app
// works the same but offers no actions.

/// An account, as Shortcuts shows and picks it.
struct AccountEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Account" }
    static var defaultQuery: AccountQuery { AccountQuery() }

    /// "<provider>/<name>", as Account.id.
    let id: String
    @Property(title: "Name") var name: String
    @Property(title: "App") var app: String
    @Property(title: "Open") var isOpen: Bool
    private let image: Data?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(app)", image: image.map { .init(data: $0) })
    }

    @MainActor
    init(_ account: Account, model: Model) {
        id = account.id
        image = Self.png(account.icon)
        name = account.title
        app = account.provider.name
        isOpen = model.isRunning(account)
    }

    private static func png(_ icon: NSImage) -> Data? {
        let size = 64
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        icon.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

/// Every account: what Shortcuts offers to pick from, and its "Find Accounts" action.
struct AccountQuery: EnumerableEntityQuery {
    @MainActor
    private func current() -> [AccountEntity] {
        guard let model = Reach.model else { return [] }
        model.refreshRunning()
        return model.accounts.map { AccountEntity($0, model: model) }
    }

    func allEntities() async throws -> [AccountEntity] { await current() }

    func entities(for identifiers: [AccountEntity.ID]) async throws -> [AccountEntity] {
        await current().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [AccountEntity] { await current() }
}

/// Opens an account, or brings it forward when it's open already.
struct OpenAccountIntent: AppIntent {
    static var title: LocalizedStringResource { "Open Account" }
    static var description: IntentDescription { IntentDescription("Opens an account, or brings it forward if it's open.") }

    @Parameter(title: "Account") var account: AccountEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$account)") }

    init() {}

    init(account: AccountEntity) { self.account = account }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let model = Reach.model, let match = model.accounts.first(where: { $0.id == account.id }) else {
            throw AccountMissing()
        }
        Reach.run { await model.openAndWait(match) }
        return .result()
    }
}

private struct AccountMissing: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "That account isn't in AI Accounts any more." }
}

/// The phrases Siri and Spotlight know.
struct AccountShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenAccountIntent(),
            phrases: [
                "Open \(\.$account) in \(.applicationName)",
                "Switch to \(\.$account) in \(.applicationName)",
                "Open an account in \(.applicationName)",
            ],
            shortTitle: "Open Account",
            systemImageName: "person.crop.rectangle.stack"
        )
    }
}
