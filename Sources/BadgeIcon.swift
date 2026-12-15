import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Draws a provider's own icon (read from the installed app, never shipped with
/// this one) with an account's logo as a rounded badge in the bottom-right corner.
enum BadgeIcon {
    static let canvas: CGFloat = 1024

    static func render(logo: NSImage?, provider: Provider = .claude) -> CGImage? {
        render(logo: logo, base: provider.icon)
    }

    /// A clean app-shaped tile, for an app that isn't installed: no logo, no letter.
    /// An app icon in the macOS shape: one that already has the usual margin is kept
    /// as it is; a full-bleed square is clipped to the rounded square inside the margin.
    static func iconShaped(_ image: NSImage) -> NSImage {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let rep = NSBitmapImageRep(cgImage: cg)
        let corner = rep.colorAt(x: 1, y: 1)?.alphaComponent ?? 0
        guard corner > 0.5 else { return image } // transparent corner: already shaped
        let size = NSSize(width: canvas, height: canvas)
        return NSImage(size: size, flipped: false) { r in
            let body = r.insetBy(dx: r.width * 100 / 1024, dy: r.height * 100 / 1024)
            NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225).addClip()
            image.draw(in: body)
            return true
        }
    }

    static let neutralTile: NSImage = NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
        let shape = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
        NSGradient(starting: NSColor(white: 0.97, alpha: 1), ending: NSColor(white: 0.80, alpha: 1))?.draw(in: shape, angle: -90)
        // A soft sheen across the top, like glass, so it reads as an app and not a hole.
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSColor(white: 1, alpha: 0.45).setFill()
        NSBezierPath(ovalIn: NSRect(x: body.minX - 120, y: body.midY + 40, width: body.width + 240, height: body.height)).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor(white: 0, alpha: 0.08).setStroke()
        shape.lineWidth = 6
        shape.stroke()
        return true
    }

    static func render(logo: NSImage?, base: NSImage) -> CGImage? {
        let size = Int(canvas)
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        base.draw(in: NSRect(x: 0, y: 0, width: canvas, height: canvas))
        if let logo { drawBadge(logo) }
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    /// The icon's rounded square on the 1024 canvas, as macOS app icons draw it.
    private static let body = NSRect(x: 100, y: 100, width: 824, height: 824)

    private static func drawBadge(_ logo: NSImage) {
        // Everything stays inside the icon's own rounded square. An icon that
        // reaches past it gets put on a grey plate by macOS 26, like an old one.
        let iconShape = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
        let size = body.width * 0.46
        let inset = body.width * 0.045
        let rect = NSRect(x: body.maxX - inset - size, y: body.minY + inset, width: size, height: size)
        let shape = NSBezierPath(roundedRect: rect, xRadius: size * 0.24, yRadius: size * 0.24)

        NSGraphicsContext.saveGraphicsState()
        iconShape.addClip()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -6)
        shadow.shadowBlurRadius = 18
        shadow.shadowColor = NSColor(white: 0, alpha: 0.3)
        shadow.set()
        NSColor.white.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        // A logo that's already a filled square (most app-style favicons) fills
        // the badge. Anything with transparent corners or another shape sits on
        // white with some room around it.
        if isFullBleedSquare(logo) {
            logo.draw(in: rect)
        } else {
            let pad = size * 0.14
            logo.draw(in: aspectFit(logo.size, in: rect.insetBy(dx: pad, dy: pad)))
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func aspectFit(_ size: NSSize, in rect: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return NSRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
    }

    private static func isFullBleedSquare(_ image: NSImage) -> Bool {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              abs(cg.width - cg.height) <= max(cg.width, cg.height) / 50,
              let rep = Optional(NSBitmapImageRep(cgImage: cg)) else { return false }
        // Sample just inside each edge's midpoint: a rounded square is opaque there.
        let w = rep.pixelsWide, h = rep.pixelsHigh, i = max(1, w / 40)
        let points = [(w / 2, i), (w / 2, h - 1 - i), (i, h / 2), (w - 1 - i, h / 2)]
        return points.allSatisfy { (rep.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0) > 0.95 }
    }

    /// Writes a multi-size .icns with ImageIO.
    static func writeICNS(_ image: CGImage, to url: URL) throws {
        let sizes = [16, 32, 64, 128, 256, 512, 1024]
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.icns.identifier as CFString, sizes.count, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        for s in sizes {
            guard let scaled = scale(image, to: s) else { continue }
            CGImageDestinationAddImage(dest, scaled, nil)
        }
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func writePNG(_ image: NSImage, to url: URL) throws {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    private static func scale(_ image: CGImage, to size: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        return ctx.makeImage()
    }
}

/// The apps' own icons wearing made-up badges, for places that stand for "your
/// accounts" in general rather than real ones: setup's heroes and Dock previews,
/// and an empty main window. An installed provider shows its real icon; one that
/// isn't installed shows the neutral tile, never a stand-in logo.
enum SampleIcons {
    /// One per provider: wearing a work badge, plain, and wearing a home badge.
    static let work = make(symbol: 1)
    static let plain = Provider.all.map(base)
    static let home = make(symbol: 0)

    /// A stack's worth for one provider, with names, for the Dock previews.
    static func stack(_ provider: Provider) -> (icons: [NSImage], names: [String]) {
        let i = Provider.all.firstIndex(of: provider) ?? 0
        return ([work[i], home[i]], ["\(provider.name) Work", "\(provider.name) Personal"])
    }

    /// Pinned in the Dock: each provider's Work, then each one's Personal.
    static var pinned: [NSImage] { work + home }

    private static func base(_ provider: Provider) -> NSImage { provider.icon }

    private static func make(symbol: Int) -> [NSImage] {
        let logo = Placeholder.symbol(symbol).image(name: "")
        return Provider.all.map { provider in
            BadgeIcon.render(logo: logo, base: base(provider)).map { NSImage(cgImage: $0, size: NSSize(width: 256, height: 256)) }
                ?? base(provider)
        }
    }
}
