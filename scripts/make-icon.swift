// Draws assets/AppIcon.icns: three app tiles fanned like a stack of profiles.
// Run: swift scripts/make-icon.swift
import AppKit

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // The macOS icon body: a light rounded square.
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let lift = NSShadow()
    lift.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    lift.shadowBlurRadius = s * 0.02
    lift.shadowColor = NSColor(white: 0, alpha: 0.25)
    lift.set()
    NSGradient(colors: [NSColor(srgbRed: 0.99, green: 0.98, blue: 0.96, alpha: 1),
                        NSColor(srgbRed: 0.93, green: 0.92, blue: 0.89, alpha: 1)])!.draw(in: bodyPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Three tiles, back to front, rotated about a point below the body.
    let tile = body.width * 0.42
    let colors = [
        NSColor(srgbRed: 0.36, green: 0.42, blue: 0.86, alpha: 1), // indigo
        NSColor(srgbRed: 0.20, green: 0.62, blue: 0.55, alpha: 1), // teal
        NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1), // clay
    ]
    let angles: [CGFloat] = [18, -18, 0]
    let pivot = CGPoint(x: s / 2, y: body.minY + body.height * 0.10)
    for (i, color) in colors.enumerated() {
        ctx.saveGState()
        ctx.translateBy(x: pivot.x, y: pivot.y)
        ctx.rotate(by: angles[i] * .pi / 180)
        ctx.translateBy(x: -pivot.x, y: -pivot.y)
        let r = NSRect(x: s / 2 - tile / 2, y: body.minY + body.height * 0.31, width: tile, height: tile)
        let path = NSBezierPath(roundedRect: r, xRadius: tile * 0.24, yRadius: tile * 0.24)
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.shadowBlurRadius = s * 0.03
        shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        color.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        // A soft top light so each tile reads as an app icon.
        NSGradient(colors: [NSColor(white: 1, alpha: 0.22), NSColor(white: 1, alpha: 0)])!.draw(in: path, angle: -90)
        ctx.restoreGState()
    }

    // A person glyph on the front tile.
    let front = NSRect(x: s / 2 - tile / 2, y: body.minY + body.height * 0.31, width: tile, height: tile)
    let config = NSImage.SymbolConfiguration(pointSize: tile * 0.46, weight: .semibold)
    let base = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    let glyph = NSImage(size: base.size, flipped: false) { r in
        base.draw(in: r)
        NSColor.white.set()
        r.fill(using: .sourceAtop)
        return true
    }
    glyph.draw(in: NSRect(x: front.midX - glyph.size.width / 2, y: front.midY - glyph.size.height / 2,
                          width: glyph.size.width, height: glyph.size.height))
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
