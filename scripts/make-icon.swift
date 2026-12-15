// Draws assets/AppIcon.icns: three glossy app cards fanned out on the app's dusk
// gradient, the front one wearing a small badge, which is what the app gives Claude's icon.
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

    // Body: the macOS icon shape, dusk gradient, warm glow low down, a lit top edge.
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let drop = NSShadow()
    drop.shadowOffset = NSSize(width: 0, height: -s * 0.012)
    drop.shadowBlurRadius = s * 0.025
    drop.shadowColor = NSColor(white: 0, alpha: 0.35)
    drop.set()
    NSGradient(colors: [rgb(0x5258C4), rgb(0x3A2A78), rgb(0x24163F)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!
        .draw(in: bodyPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    NSGradient(colors: [rgb(0xE07A52, 0.7), rgb(0xE07A52, 0)])!
        .draw(fromCenter: NSPoint(x: s / 2, y: body.minY + body.height * 0.12), radius: 0,
              toCenter: NSPoint(x: s / 2, y: body.minY + body.height * 0.12), radius: body.width * 0.62, options: [])
    NSGradient(colors: [rgb(0x9AA4FF, 0.35), rgb(0x9AA4FF, 0)])!
        .draw(fromCenter: NSPoint(x: body.minX + body.width * 0.2, y: body.maxY), radius: 0,
              toCenter: NSPoint(x: body.minX + body.width * 0.2, y: body.maxY), radius: body.width * 0.6, options: [])
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    let rim = NSBezierPath(roundedRect: body.insetBy(dx: s * 0.002, dy: s * 0.002), xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    rim.lineWidth = max(1, s * 0.004)
    rgb(0xFFFFFF, 0.18).setStroke()
    rim.stroke()
    NSGraphicsContext.restoreGraphicsState()

    // Cards, back to front, fanned about a point below the body.
    let card = body.width * 0.44
    let cardY = body.minY + body.height * 0.29
    let cards: [(top: UInt32, bottom: UInt32, angle: CGFloat)] = [
        (0x8E98FF, 0x5B62E0, 17),   // indigo
        (0x5FD6BA, 0x2A9A82, -17),  // teal
        (0xF7A47F, 0xD9653C, 0),    // clay, in front
    ]
    let pivot = CGPoint(x: s / 2, y: body.minY - body.height * 0.05)
    for (i, c) in cards.enumerated() {
        ctx.saveGState()
        ctx.translateBy(x: pivot.x, y: pivot.y)
        ctx.rotate(by: c.angle * .pi / 180)
        ctx.translateBy(x: -pivot.x, y: -pivot.y)
        let r = NSRect(x: s / 2 - card / 2, y: cardY, width: card, height: card)
        let path = NSBezierPath(roundedRect: r, xRadius: card * 0.235, yRadius: card * 0.235)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.016)
        shadow.shadowBlurRadius = s * 0.035
        shadow.shadowColor = NSColor(white: 0, alpha: 0.4)
        shadow.set()
        NSGradient(starting: rgb(c.top), ending: rgb(c.bottom))!.draw(in: path, angle: -90)
        NSGraphicsContext.restoreGraphicsState()

        // Gloss on the top half and a hairline edge.
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        NSGradient(colors: [NSColor(white: 1, alpha: 0.32), NSColor(white: 1, alpha: 0)])!
            .draw(in: NSRect(x: r.minX, y: r.midY, width: r.width, height: r.height / 2), angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        path.lineWidth = max(1, s * 0.003)
        NSColor(white: 1, alpha: 0.28).setStroke()
        path.stroke()

        if i == cards.count - 1 {
            // The front card: a person.
            let config = NSImage.SymbolConfiguration(pointSize: card * 0.44, weight: .semibold)
            let base = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
            let glyph = NSImage(size: base.size, flipped: false) { g in
                base.draw(in: g); NSColor.white.set(); g.fill(using: .sourceAtop); return true
            }
            glyph.draw(in: NSRect(x: r.midX - glyph.size.width / 2 - card * 0.04, y: r.midY - glyph.size.height / 2 + card * 0.03,
                                  width: glyph.size.width, height: glyph.size.height))
        }

        // The front card wears a badge in its corner, as each account's icon does.
        if i == cards.count - 1 {
        let b = card * 0.36
        let badge = NSRect(x: r.maxX - b * 0.78, y: r.minY - b * 0.22, width: b, height: b)
        let badgePath = NSBezierPath(roundedRect: badge, xRadius: b * 0.26, yRadius: b * 0.26)
        NSGraphicsContext.saveGraphicsState()
        let bs = NSShadow()
        bs.shadowOffset = NSSize(width: 0, height: -s * 0.006)
        bs.shadowBlurRadius = s * 0.014
        bs.shadowColor = NSColor(white: 0, alpha: 0.35)
        bs.set()
        NSGradient(starting: .white, ending: rgb(0xE9E6F2))!.draw(in: badgePath, angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        let dot = badge.insetBy(dx: b * 0.27, dy: b * 0.27)
        NSGradient(starting: rgb(0x5FD6BA), ending: rgb(0x2A9A82))!.draw(in: NSBezierPath(ovalIn: dot), angle: -90)
        }
        ctx.restoreGState()
    }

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
