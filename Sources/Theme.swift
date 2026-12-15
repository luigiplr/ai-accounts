import SwiftUI

/// The app's look: a dusk gradient (the icon's indigo, plum and clay), frosted
/// glass surfaces, and the accounts' own icons as the hero.
enum Theme {
    static let indigo = Color(red: 0.20, green: 0.22, blue: 0.52)
    static let plum = Color(red: 0.25, green: 0.14, blue: 0.36)
    static let night = Color(red: 0.09, green: 0.08, blue: 0.17)
    static let clay = Color(red: 0.86, green: 0.47, blue: 0.34)
    static let teal = Color(red: 0.30, green: 0.75, blue: 0.66)
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.indigo, Theme.plum, Theme.night],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Theme.clay.opacity(0.45), .clear],
                           center: UnitPoint(x: 0.22, y: 0.95), startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Color(red: 0.45, green: 0.50, blue: 0.95).opacity(0.35), .clear],
                           center: UnitPoint(x: 0.05, y: 0.0), startRadius: 0, endRadius: 380)
            RadialGradient(colors: [Theme.teal.opacity(0.16), .clear],
                           center: UnitPoint(x: 1.0, y: 0.15), startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

/// A frosted panel with a hairline edge.
struct Glass: ViewModifier {
    var radius: CGFloat = 14
    var highlighted = false
    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.white.opacity(highlighted ? 0.12 : 0.07))
                    .background(.ultraThinMaterial.opacity(0.5), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
    }
}

extension View {
    func glass(radius: CGFloat = 14, highlighted: Bool = false) -> some View {
        modifier(Glass(radius: radius, highlighted: highlighted))
    }
}

/// Capsule buttons: `.prominent` is the one main action on a screen.
struct PillButtonStyle: ButtonStyle {
    var prominent = false
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 14 : 12.5, weight: .semibold))
            .padding(.horizontal, large ? 22 : 13)
            .padding(.vertical, large ? 10 : 6)
            .foregroundStyle(prominent ? Theme.plum : .white)
            .background {
                if prominent {
                    Capsule().fill(LinearGradient(colors: [.white, Color(white: 0.88)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .white.opacity(0.25), radius: 12)
                } else {
                    Capsule().fill(.white.opacity(configuration.isPressed ? 0.22 : 0.12))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                }
            }
            .opacity(enabled ? (configuration.isPressed && prominent ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// The accounts' icons fanned out and floating, over a soft glow.
struct HeroStack: View {
    let icons: [NSImage]
    var size: CGFloat = 150
    var trailingPlus = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var float = false

    var body: some View {
        let shown = Array(icons.prefix(3))
        let angles: [CGFloat] = shown.count == 1 ? [0] : shown.count == 2 ? [-9, 9] : [-14, 14, 0]
        let offsets: [CGFloat] = shown.count == 1 ? [0] : shown.count == 2 ? [-0.22, 0.22] : [-0.34, 0.34, 0]
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [Theme.clay.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: size))
                .frame(width: size * 2.2, height: size * 1.1)
                .offset(y: size * 0.55)
                .blur(radius: 20)
            Circle()
                .fill(.white.opacity(0.06))
                .frame(width: size * 1.9, height: size * 1.9)
                .blur(radius: 2)
            ForEach(Array(shown.enumerated()), id: \.offset) { i, icon in
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size * (i == shown.count - 1 ? 1 : 0.82), height: size * (i == shown.count - 1 ? 1 : 0.82))
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 12)
                    .rotationEffect(.degrees(angles[i]), anchor: .bottom)
                    .offset(x: size * offsets[i], y: (i == shown.count - 1 ? 0 : size * 0.06) + (float ? -5 : 5) * (i == shown.count - 1 ? 1 : 0.6))
            }
            if trailingPlus {
                Image(systemName: "plus")
                    .font(.system(size: size * 0.16, weight: .bold))
                    .foregroundStyle(Theme.plum)
                    .frame(width: size * 0.3, height: size * 0.3)
                    .background(Circle().fill(.white).shadow(color: .white.opacity(0.4), radius: 10))
                    .offset(x: size * 0.42, y: size * 0.4 + (float ? -5 : 5))
            }
        }
        .frame(width: size * 2.1, height: size * 1.9)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { float = true }
        }
        .accessibilityHidden(true)
    }
}

/// A glass orb holding a symbol: the hero for setup steps.
struct Orb: View {
    let symbol: String
    var size: CGFloat = 190
    var tint: Color = Theme.clay

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: size * 0.75))
                .frame(width: size * 1.6, height: size * 1.6)
                .blur(radius: 24)
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .background(.ultraThinMaterial.opacity(0.6), in: Circle())
                .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.3), radius: 24, y: 16)
            Circle()
                .fill(.white.opacity(0.35))
                .frame(width: size * 0.16, height: size * 0.16)
                .blur(radius: 6)
                .offset(x: -size * 0.24, y: -size * 0.26)
            Image(systemName: symbol)
                .font(.system(size: size * 0.34, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: tint.opacity(0.8), radius: 14)
        }
        .frame(width: size * 1.6, height: size * 1.6)
        .accessibilityHidden(true)
    }
}

struct StatusDot: View {
    let on: Bool
    var body: some View {
        Circle()
            .fill(on ? Theme.teal : .white.opacity(0.3))
            .frame(width: 7, height: 7)
            .shadow(color: on ? Theme.teal : .clear, radius: 4)
    }
}
