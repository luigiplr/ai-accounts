// Sets up demo accounts for scripts/screenshots.sh, in the home folder that
// CFFIXED_USER_HOME points at. Built with the app's own sources.
import AppKit

func logo(_ symbol: String, _ top: NSColor, _ bottom: NSColor) -> NSImage {
    NSImage(size: NSSize(width: 512, height: 512), flipped: false) { r in
        NSGradient(starting: top, ending: bottom)?.draw(in: r, angle: -90)
        let config = NSImage.SymbolConfiguration(pointSize: 250, weight: .semibold)
        let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
        let glyph = NSImage(size: base.size, flipped: false) { g in
            base.draw(in: g); NSColor.white.set(); g.fill(using: .sourceAtop); return true
        }
        glyph.draw(in: NSRect(x: r.midX - glyph.size.width / 2, y: r.midY - glyph.size.height / 2,
                              width: glyph.size.width, height: glyph.size.height))
        return true
    }
}

let out = CommandLine.arguments[1]
let demos: [(String, NSImage)] = [
    ("Northwind", logo("wind", NSColor(srgbRed: 0.18, green: 0.55, blue: 0.85, alpha: 1), NSColor(srgbRed: 0.10, green: 0.36, blue: 0.70, alpha: 1))),
    ("Lumen Studio", logo("sun.max.fill", NSColor(srgbRed: 0.99, green: 0.74, blue: 0.25, alpha: 1), NSColor(srgbRed: 0.95, green: 0.52, blue: 0.16, alpha: 1))),
    ("Fieldwork", logo("leaf.fill", NSColor(srgbRed: 0.36, green: 0.74, blue: 0.42, alpha: 1), NSColor(srgbRed: 0.16, green: 0.52, blue: 0.32, alpha: 1))),
]
try Launcher.write(name: Launcher.personalName, logo: nil)
for (name, image) in demos.prefix(2) { try Launcher.write(name: name, logo: image) }
// The third one's logo is what the add sheet shows.
try BadgeIcon.writePNG(demos[2].1, to: URL(fileURLWithPath: out))
print("demo accounts ready")
