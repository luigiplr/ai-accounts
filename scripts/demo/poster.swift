// The landing page's still images, from its video or a still:
//   poster <demo.mp4|hero.png> <poster.png> <og.png>
// poster.png: the video's last frame (the Dock options on), full size.
// og.png: 1200×630 share image, that frame on the page's colour cloud.
import AppKit
import AVFoundation

let video = URL(fileURLWithPath: CommandLine.arguments[1])
let asset = AVURLAsset(url: video)
let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero

let done = DispatchSemaphore(value: 0)
Task {
    defer { done.signal() }
    do {
    let frame: CGImage
    if video.pathExtension == "png", let still = NSImage(contentsOf: video)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        frame = still
    } else {
        let duration = try await asset.load(.duration)
        let at = CMTimeSubtract(duration, CMTime(value: 1, timescale: 10))
        frame = try await generator.image(at: at).image
    }
    try NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: CommandLine.arguments[2]))

    let w = 1200, h = 630
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(srgbRed: 0.985, green: 0.98, blue: 0.97, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let blobs: [(CGFloat, CGFloat, CGFloat, CGColor)] = [
        (220, 120, 380, CGColor(srgbRed: 0.88, green: 0.48, blue: 0.32, alpha: 0.9)),
        (1000, 160, 360, CGColor(srgbRed: 0.36, green: 0.42, blue: 0.86, alpha: 0.8)),
        (640, 40, 300, CGColor(srgbRed: 0.97, green: 0.66, blue: 0.40, alpha: 0.8)),
        (980, 520, 260, CGColor(srgbRed: 0.30, green: 0.75, blue: 0.66, alpha: 0.6)),
    ]
    for (x, y, r, c) in blobs {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [c, c.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
    let fw = 720.0, fh = fw * Double(frame.height) / Double(frame.width)
    let rect = CGRect(x: (Double(w) - fw) / 2, y: (Double(h) - fh) / 2, width: fw, height: fh)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil))
    ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil))
    ctx.clip()
    ctx.draw(frame, in: rect)
    try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
    } catch {
        print("poster failed: \(error)")
    }
}
done.wait()
