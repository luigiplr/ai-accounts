// Draws assets/dmg-background.tiff, the picture behind the disk image's window: the app's
// dusk (Theme.swift's indigo, plum and clay, the icon's violet) with an arrow from the app
// to Applications. One TIFF with a 1x and a 2x image, so it's sharp on Retina.
// Run: swift scripts/make-dmg-background.swift
//
// Finder draws the icons' names itself, black in Light Mode and white in Dark Mode, so the
// band they sit in is a mid tone that both read on (about 4.5:1 either way).
// The layout matches scripts/dmg-settings.py: 660 x 400 points under the title bar, 128-point icons
// centred at (165, 180) and (495, 180).
import AppKit

let width = 660, height = 400
let app = CGPoint(x: 165, y: 180), applications = CGPoint(x: 495, y: 180)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func draw(scale: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height) // 144 dpi at 2x, so Finder takes it as the Retina image
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    let ctx = context.cgContext
    // Top-left origin in points, like Finder's icon positions. The context is already in points
    // (rep.size), so the 2x image needs no scale of its own.
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    let w = CGFloat(width), h = CGFloat(height)
    let all = NSRect(x: 0, y: 0, width: w, height: h)

    // Dusk: deep indigo overhead, lighter plum where the names sit, clay at the horizon.
    NSGradient(colors: [rgb(0x24255C), rgb(0x3B2F78), rgb(0x5E4D94), rgb(0x7E5F92), rgb(0x9A6A7A)],
               atLocations: [0, 0.32, 0.62, 0.8, 1], colorSpace: .sRGB)!
        .draw(in: all, angle: 90)
    func glow(_ color: NSColor, at p: CGPoint, radius: CGFloat) {
        NSGradient(colors: [color, color.withAlphaComponent(0)])!
            .draw(fromCenter: p, radius: 0, toCenter: p, radius: radius, options: [])
    }
    glow(rgb(0xDB7857, 0.38), at: CGPoint(x: w * 0.2, y: h * 1.05), radius: 330) // Theme.clay, low on the left
    glow(rgb(0x7280F2, 0.30), at: CGPoint(x: w * 0.04, y: 0), radius: 300)       // the Backdrop's blue, top left
    glow(rgb(0x4DBFA8, 0.13), at: CGPoint(x: w, y: h * 0.12), radius: 300)       // Theme.teal, faint, top right

    // A soft halo behind each icon, as the app's hero stack has.
    for p in [app, applications] {
        glow(NSColor(white: 1, alpha: 0.09), at: p, radius: 84)
    }

    // The arrow: a shallow arc from the app to Applications, fading in, with a rounded head.
    let start = CGPoint(x: app.x + 92, y: app.y), end = CGPoint(x: applications.x - 92, y: applications.y)
    let arc = NSBezierPath()
    arc.move(to: start)
    arc.curve(to: end, controlPoint1: CGPoint(x: start.x + 40, y: start.y - 22), controlPoint2: CGPoint(x: end.x - 40, y: end.y - 22))
    arc.lineWidth = 3
    arc.lineCapStyle = .round
    let head = NSBezierPath()
    head.move(to: CGPoint(x: end.x - 13, y: end.y - 12))
    head.line(to: end)
    head.line(to: CGPoint(x: end.x - 16, y: end.y + 6))
    head.lineWidth = 3
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -1) // down, in a flipped context
    shadow.shadowBlurRadius = 6
    shadow.shadowColor = rgb(0x140C30, 0.45)
    shadow.set()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    // Stroke, then paint a left-to-right fade through it.
    ctx.saveGState()
    ctx.setLineWidth(3)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.addPath(arc.cgPath)
    ctx.addPath(head.cgPath)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    NSGradient(colors: [NSColor(white: 1, alpha: 0.35), NSColor(white: 1, alpha: 0.95)])!
        .draw(in: NSRect(x: start.x - 4, y: start.y - 40, width: end.x - start.x + 8, height: 80), angle: 0)
    ctx.restoreGState()
    ctx.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()

    // The hint, under the arrow.
    let hint = NSAttributedString(string: "Drag to Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor(white: 1, alpha: 0.88),
        .kern: 0.2,
        .shadow: { let s = NSShadow(); s.shadowOffset = NSSize(width: 0, height: -1); s.shadowBlurRadius = 4
                   s.shadowColor = rgb(0x140C30, 0.5); return s }(),
    ])
    let size = hint.size()
    hint.draw(at: CGPoint(x: (w - size.width) / 2, y: app.y + 14))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "build/dmg-background")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let one = dir.appendingPathComponent("background.png"), two = dir.appendingPathComponent("background@2x.png")
try! draw(scale: 1).write(to: one)
try! draw(scale: 2).write(to: two)
try? FileManager.default.createDirectory(at: URL(fileURLWithPath: "assets"), withIntermediateDirectories: true)
// tiffutil keeps both images in one file, the way Finder looks for a Retina background.
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
p.arguments = ["-cathidpicheck", one.path, two.path, "-out", "assets/dmg-background.tiff"]
try! p.run(); p.waitUntilExit()
precondition(p.terminationStatus == 0, "tiffutil failed")
print("wrote assets/dmg-background.tiff")
