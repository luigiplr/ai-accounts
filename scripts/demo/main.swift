// Sets up demo accounts for scripts/screenshots.sh, in the home folder that
// CFFIXED_USER_HOME points at. Built with the app's own sources. The companies
// and their marks are made up.
import AppKit

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

func mark(_ draw: @escaping (NSRect) -> Void) -> NSImage {
    NSImage(size: NSSize(width: 512, height: 512), flipped: false) { r in draw(r); return true }
}

// Northwind: a filled tile with a bold geometric N and a compass notch.
let northwind = mark { r in
    NSGradient(starting: rgb(0x1E3A8A), ending: rgb(0x0F1E4A))!.draw(in: r, angle: -90)
    let n = NSBezierPath()
    n.move(to: NSPoint(x: 128, y: 120)); n.line(to: NSPoint(x: 128, y: 392)); n.line(to: NSPoint(x: 196, y: 392))
    n.line(to: NSPoint(x: 316, y: 220)); n.line(to: NSPoint(x: 316, y: 392)); n.line(to: NSPoint(x: 384, y: 392))
    n.line(to: NSPoint(x: 384, y: 120)); n.line(to: NSPoint(x: 316, y: 120)); n.line(to: NSPoint(x: 196, y: 292))
    n.line(to: NSPoint(x: 196, y: 120)); n.close()
    NSColor.white.setFill(); n.fill()
    let notch = NSBezierPath()
    notch.move(to: NSPoint(x: 384, y: 392)); notch.line(to: NSPoint(x: 430, y: 438)); notch.line(to: NSPoint(x: 384, y: 438)); notch.close()
    rgb(0x38BDF8).setFill(); notch.fill()
}

// Lumen Studio: a sunrise of arcs over a horizon line, on transparency.
let lumen = mark { r in
    let c = NSPoint(x: 256, y: 190)
    let colors: [UInt32] = [0xF97316, 0xFB923C, 0xFDBA74]
    for (i, radius) in [70.0, 128.0, 186.0].enumerated() {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: c, radius: radius, startAngle: 0, endAngle: 180)
        if i == 0 { arc.close(); rgb(colors[i]).setFill(); arc.fill() } else {
            arc.lineWidth = 34; arc.lineCapStyle = .round; rgb(colors[i]).setStroke(); arc.stroke()
        }
    }
    let horizon = NSBezierPath(roundedRect: NSRect(x: 50, y: 150, width: 412, height: 30), xRadius: 15, yRadius: 15)
    rgb(0x7C2D12).setFill(); horizon.fill()
}

// Fieldwork: rolling rows of a field, in three greens, on transparency.
let fieldwork = mark { r in
    let greens: [UInt32] = [0x166534, 0x22A55B, 0x86EFAC]
    for (i, g) in greens.enumerated() {
        let y = 150 + CGFloat(i) * 92
        let row = NSBezierPath()
        row.move(to: NSPoint(x: 70, y: y))
        row.curve(to: NSPoint(x: 442, y: y + 40), controlPoint1: NSPoint(x: 190, y: y + 90), controlPoint2: NSPoint(x: 320, y: y - 50))
        row.lineWidth = 50; row.lineCapStyle = .round
        rgb(g).setStroke(); row.stroke()
    }
}

let out = CommandLine.arguments[1]
try Launcher.write(name: Launcher.personalName, provider: .claude, logo: nil)
try Launcher.write(name: "Lumen Studio", provider: .claude, logo: lumen)
// Kimi's accounts get a stack of their own, when Kimi is installed.
if Provider.kimi.isInstalled { try Launcher.write(name: "Northwind", provider: .kimi, logo: northwind) }
// ChatGPT, when it's installed, so the pictures show more than one app.
if Provider.chatgpt.isInstalled {
    try Launcher.write(name: "Northwind", provider: .chatgpt, logo: northwind)
}
// Fieldwork's mark is what the add sheet shows.
try BadgeIcon.writePNG(fieldwork, to: URL(fileURLWithPath: out))

// The badged icons and logos the landing page shows, when asked for.
if CommandLine.arguments.count > 2 {
    let dir = URL(fileURLWithPath: CommandLine.arguments[2])
    func icon(_ logo: NSImage?, _ name: String) throws {
        guard let cg = BadgeIcon.render(logo: logo) else { return }
        try BadgeIcon.writePNG(NSImage(cgImage: cg, size: NSSize(width: 256, height: 256)), to: dir.appending(path: "\(name).png"))
    }
    try icon(nil, "icon-personal")
    try icon(northwind, "icon-northwind")
    try icon(lumen, "icon-lumen")
    try icon(fieldwork, "icon-fieldwork")
    for (logo, name) in [(northwind, "logo-northwind"), (lumen, "logo-lumen"), (fieldwork, "logo-fieldwork")] {
        try BadgeIcon.writePNG(logo, to: dir.appending(path: "\(name).png"))
    }
}
print("demo accounts ready")
