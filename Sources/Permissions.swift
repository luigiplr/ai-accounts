import SwiftUI
import Combine

/// macOS's App Management permission (Privacy & Security → App Management) guards
/// changes to other developers' apps. Setting the badge on an account's copy of
/// an app (Claude.app, say) is such a change. There's no API to read the setting, so this tries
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

/// The permission step's hero: the apps' icons in a stack, with account badges
/// popping on and off until the permission is given, then staying on.
struct PermissionHero: View {
    let allowed: Bool
    @State private var showBadge = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let timer = Timer.publish(every: 1.8, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.teal.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 190))
                .frame(width: 320, height: 320)
                .blur(radius: 20)
            HeroStack(icons: SampleIcons.plain.reversed(), size: 150, alternate: SampleIcons.work.reversed(), showAlternate: showBadge)
            if allowed {
                // On the front card's top corner, like a seal on it.
                CheckSeal()
                    .offset(x: 62, y: -60)
                    .transition(.identity)
            }
        }
        .frame(width: 340, height: 340)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: allowed)
        .onAppear { showBadge = allowed || reduceMotion }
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

/// A teal seal with a white rim: springs in with a slight turn, draws its check,
/// and sends one soft ring outwards. Reduced motion shows it settled.
private struct CheckSeal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var drawn: CGFloat = 0
    @State private var ring = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Theme.teal.opacity(ring ? 0 : 0.6), lineWidth: 2)
                .frame(width: 46, height: 46)
                .scaleEffect(ring ? 1.9 : 1)
            Circle()
                .fill(LinearGradient(colors: [Theme.teal.opacity(0.95), Theme.teal], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
            CheckShape()
                .trim(from: 0, to: drawn)
                .stroke(.white, style: StrokeStyle(lineWidth: 3.6, lineCap: .round, lineJoin: .round))
                .frame(width: 18, height: 14)
        }
        .scaleEffect(shown ? 1 : 0.3)
        .rotationEffect(.degrees(shown ? 0 : -25))
        .opacity(shown ? 1 : 0)
        .onAppear {
            if reduceMotion { shown = true; drawn = 1; return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.55)) { shown = true }
            withAnimation(.easeOut(duration: 0.28).delay(0.16)) { drawn = 1 }
            withAnimation(.easeOut(duration: 0.8).delay(0.2)) { ring = true }
        }
    }
}

private struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.05))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}
