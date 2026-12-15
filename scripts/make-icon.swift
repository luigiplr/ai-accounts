// Draws assets/AppIcon.icns: two white account cards on a bright indigo square, the
// front one with a person and a badge in its corner, which is what the app gives each
// account. Built for contrast, so it still reads at Dock and menu sizes.
// Run: swift scripts/make-icon.swift
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Body: the macOS icon square, bright indigo to violet, lit from the top.
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let drop = NSShadow()
    drop.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    drop.shadowBlurRadius = s * 0.025
    drop.shadowColor = NSColor(white: 0, alpha: 0.3)
    drop.set()
    NSGradient(colors: [rgb(0x7A6BFF), rgb(0x5B4BE8), rgb(0x3D2CB8)], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
        .draw(in: bodyPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    NSGradient(colors: [NSColor(white: 1, alpha: 0.28), NSColor(white: 1, alpha: 0)])!
        .draw(fromCenter: NSPoint(x: s * 0.3, y: body.maxY), radius: 0,
              toCenter: NSPoint(x: s * 0.3, y: body.maxY), radius: body.width * 0.75, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // Two cards, the back one turned and frosted, the front one upright and solid.
    let card = body.width * 0.5
    let radius = card * 0.23
    func cardRect(dx: CGFloat, dy: CGFloat) -> NSRect {
        NSRect(x: s / 2 - card / 2 + dx, y: s / 2 - card / 2 + dy, width: card, height: card)
    }
    // Back card.
    ctx.saveGState()
    let back = cardRect(dx: card * 0.16, dy: card * 0.14)
    ctx.translateBy(x: back.midX, y: back.midY)
    ctx.rotate(by: -10 * .pi / 180)
    ctx.translateBy(x: -back.midX, y: -back.midY)
    let backPath = NSBezierPath(roundedRect: back, xRadius: radius, yRadius: radius)
    NSColor(white: 1, alpha: 0.42).setFill()
    backPath.fill()
    backPath.lineWidth = max(1, s * 0.004)
    NSColor(white: 1, alpha: 0.5).setStroke()
    backPath.stroke()
    ctx.restoreGState()

    // Front card.
    let front = cardRect(dx: -card * 0.1, dy: -card * 0.08)
    let frontPath = NSBezierPath(roundedRect: front, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let lift = NSShadow()
    lift.shadowOffset = NSSize(width: 0, height: -s * 0.018)
    lift.shadowBlurRadius = s * 0.04
    lift.shadowColor = rgb(0x1E1270, 0.45)
    lift.set()
    NSGradient(starting: .white, ending: rgb(0xEEEBFF))!.draw(in: frontPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // A person, bold, in the body's indigo.
    let config = NSImage.SymbolConfiguration(pointSize: card * 0.5, weight: .bold)
    let base = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    let glyph = NSImage(size: base.size, flipped: false) { g in
        base.draw(in: g); rgb(0x4A39D6).set(); g.fill(using: .sourceAtop); return true
    }
    glyph.draw(in: NSRect(x: front.midX - glyph.size.width / 2 - card * 0.03, y: front.midY - glyph.size.height / 2 + card * 0.02,
                          width: glyph.size.width, height: glyph.size.height))

    // The badge: a coral square with a white rim, over the front card's corner.
    let b = card * 0.42
    let badge = NSRect(x: front.maxX - b * 0.72, y: front.minY - b * 0.28, width: b, height: b)
    let badgePath = NSBezierPath(roundedRect: badge, xRadius: b * 0.28, yRadius: b * 0.28)
    NSGraphicsContext.saveGraphicsState()
    let bs = NSShadow()
    bs.shadowOffset = NSSize(width: 0, height: -s * 0.008)
    bs.shadowBlurRadius = s * 0.018
    bs.shadowColor = rgb(0x1E1270, 0.4)
    bs.set()
    NSColor.white.setFill()
    badgePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    let inner = badge.insetBy(dx: b * 0.1, dy: b * 0.1)
    NSGradient(starting: rgb(0xFF9A6B), ending: rgb(0xF0603A))!
        .draw(in: NSBezierPath(roundedRect: inner, xRadius: b * 0.2, yRadius: b * 0.2), angle: -90)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: "build/AppIcon.iconset")
try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try! draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try! draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try? FileManager.default.createDirectory(at: URL(fileURLWithPath: "assets"), withIntermediateDirectories: true)
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "assets/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
print("wrote assets/AppIcon.icns")
