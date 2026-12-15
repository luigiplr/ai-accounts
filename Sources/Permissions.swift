import SwiftUI
import Combine

/// macOS's App Management permission (Privacy & Security → App Management) guards
/// changes to other developers' apps. Setting the badge on an account's copy of
/// Claude.app is such a change. There's no API to read the setting, so this tries
/// the real thing on a throwaway clone and reports whether the badge stuck.
enum AppManagement {
    enum State: Equatable { case unknown, checking, allowed, blocked }

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")!

    static func check() async -> State {
        guard let app = Provider.all.first(where: { $0.separation?.ownCopy == true && $0.isInstalled })?.app else { return .unknown }
        let probe = Paths.instances.appending(path: ".probe-\(UUID().uuidString).app", directoryHint: .isDirectory)
        let fm = FileManager.default
        // copyItem clones on APFS, so this is quick and takes no real space.
        let copied = await Task.detached(priority: .userInitiated) { () -> Bool in
            do {
                try fm.createDirectory(at: Paths.instances, withIntermediateDirectories: true)
                try fm.copyItem(at: app, to: probe)
                return true
            } catch { return false }
        }.value
        guard copied else { return .unknown }
        let icon = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { r in
            NSColor.systemOrange.setFill(); r.fill(); return true
        }
        let ok = NSWorkspace.shared.setIcon(icon, forFile: probe.path)
            && fm.fileExists(atPath: probe.appending(path: "Icon\r").path)
        await Task.detached { try? fm.removeItem(at: probe) }.value
        return ok ? .allowed : .blocked
    }
}

/// The permission step's hero: Claude's icon, with an account badge popping on
/// and off until the permission is given, then staying on.
struct PermissionHero: View {
    let allowed: Bool
    @State private var showBadge = false
    @State private var plain: NSImage?
    @State private var badged: NSImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let timer = Timer.publish(every: 1.6, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.teal.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 190))
                .frame(width: 320, height: 320)
                .blur(radius: 20)
            ZStack {
                if let plain { Image(nsImage: plain).resizable() }
                if let badged {
                    Image(nsImage: badged).resizable()
                        .opacity(showBadge ? 1 : 0)
                        .scaleEffect(showBadge ? 1 : 0.97)
                }
            }
            .frame(width: 180, height: 180)
            .shadow(color: .black.opacity(0.35), radius: 20, y: 12)
            .animation(.spring(response: 0.45, dampingFraction: 0.6), value: showBadge)

            if allowed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 34))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Theme.teal)
                    .shadow(color: Theme.teal.opacity(0.7), radius: 10)
                    .offset(x: -70, y: -70)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 340, height: 340)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: allowed)
        .onAppear {
            if let p = BadgeIcon.render(logo: nil) { plain = NSImage(cgImage: p, size: NSSize(width: 180, height: 180)) }
            let logo = Placeholder.symbol(1).image(name: "Work")
            if let b = BadgeIcon.render(logo: logo) { badged = NSImage(cgImage: b, size: NSSize(width: 180, height: 180)) }
            showBadge = allowed || reduceMotion
        }
        .onChange(of: allowed) { _, now in if now { showBadge = true } }
        .onReceive(timer) { _ in
            guard !allowed, !reduceMotion else { return }
            showBadge.toggle()
        }
        .accessibilityHidden(true)
    }
}

/// A small copy of the System Settings row to turn on, with its switch flipping
/// on by itself while the permission is missing, so it's clear what to do.
struct SettingsMock: View {
    let allowed: Bool
    let checking: Bool
    @State private var demoOn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let timer = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").font(.system(size: 10))
                Text("Privacy & Security  ›  App Management")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.5))
            .padding(.horizontal, 14)
            .padding(.top, 11)
            .padding(.bottom, 8)
            Divider().overlay(.white.opacity(0.1))
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
                Text("AI Accounts")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                if checking {
                    ProgressView().controlSize(.small)
                } else {
                    MockSwitch(on: allowed || demoOn)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .glass(radius: 14, highlighted: allowed)
        .onReceive(timer) { _ in
            guard !allowed, !checking, !reduceMotion else { return }
            demoOn.toggle()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(allowed ? "App Management is on" : "Turn on AI Accounts under App Management")
    }
}

private struct MockSwitch: View {
    let on: Bool
    var body: some View {
        Capsule()
            .fill(on ? Theme.teal : .white.opacity(0.2))
            .frame(width: 34, height: 20)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 16, height: 16).padding(2)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: on)
    }
}
