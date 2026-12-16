import AppKit
import SwiftUI

/// Helps with App Management the way Bartender does: opens System Settings at the
/// right page, and floats a small panel beside it holding AI Accounts' icon, which
/// can be dragged straight into the list. It watches for the permission and closes
/// itself, bringing AI Accounts back, once it's on.
@MainActor
enum PermissionHelper {
    private static var panel: NSPanel?
    private static var watching: Task<Void, Never>?

    /// Opens Settings and the helper. `granted` runs once the permission is on.
    static func start(granted: @escaping @MainActor () -> Void) {
        NSWorkspace.shared.open(AppManagement.settingsURL)
        show()
        watching?.cancel()
        watching = Task { @MainActor in
            // Settings takes a moment to open; place the panel beside its window.
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(400))
                place()
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                if await AppManagement.check() == .allowed {
                    stop()
                    NSApp.activate()
                    granted()
                    return
                }
                place()
            }
        }
    }

    static func stop() {
        watching?.cancel()
        watching = nil
        panel?.close()
        panel = nil
    }

    private static func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 120),
                            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel, .utilityWindow],
                            backing: .buffered, defer: false)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentViewController = NSHostingController(rootView: HelperView())
            panel = p
        }
        place()
        panel?.orderFrontRegardless()
    }

    /// Below System Settings' window when it's on screen, else low and centred.
    private static func place() {
        guard let panel, let screen = NSScreen.main else { return }
        let size = panel.frame.size
        var origin = NSPoint(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 80)
        if let settings = settingsWindowFrame() {
            // CoreGraphics measures from the top of the main screen; AppKit from the bottom.
            let top = (NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY) - settings.maxY
            origin = NSPoint(x: settings.midX - size.width / 2, y: max(top - size.height - 12, screen.visibleFrame.minY + 12))
        }
        panel.setFrameOrigin(origin)
    }

    private static func settingsWindowFrame() -> CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in list where (w["kCGWindowOwnerName"] as? String) == "System Settings" && (w["kCGWindowLayer"] as? Int) == 0 {
            if let b = w["kCGWindowBounds"] as? [String: Any],
               let rect = CGRect(dictionaryRepresentation: b as CFDictionary), rect.height > 200 {
                return rect
            }
        }
        return nil
    }
}

private struct HelperView: View {
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                .scaleEffect(hovering ? 1.06 : 1)
                .animation(.snappy(duration: 0.2), value: hovering)
                .onHover { hovering = $0 }
                .onDrag { NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider() }
                .help("Drag into the App Management list")
            VStack(alignment: .leading, spacing: 4) {
                Text("Drag AI Accounts into the list")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Then turn it on. This closes by itself once it's allowed.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 26)
        .padding(.bottom, 18)
        .frame(width: 360)
        .background(Backdrop())
        .environment(\.colorScheme, .dark)
    }
}
