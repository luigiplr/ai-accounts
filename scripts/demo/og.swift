// The site's 1200×630 share image: the wordmark, the headline and the apps it works
// with on the left, the real app window coming in from the right.
//   og <hero.png> <icon.png> <out.png>
import AppKit

let args = CommandLine.arguments
guard args.count == 4,
      let hero = NSImage(contentsOfFile: args[1]),
      let icon = NSImage(contentsOfFile: args[2]) else {
    FileHandle.standardError.write("usage: og <hero.png> <icon.png> <out.png>\n".data(using: .utf8)!)
    exit(2)
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

let W: CGFloat = 1200, H: CGFloat = 630, scale: CGFloat = 2
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// The page's warm off-white, with the same colour clouds as the site's hero.
rgb(0xFBFAF8).setFill()
NSRect(x: 0, y: 0, width: W, height: H).fill()
for (x, y, r, c) in [(1050.0, 80.0, 420.0, rgb(0x6C74EE, 0.55)), (760.0, 620.0, 380.0, rgb(0xF08A5D, 0.5)),
                     (1180.0, 560.0, 300.0, rgb(0x57C9B0, 0.35)), (420.0, -80.0, 360.0, rgb(0xFFB26B, 0.3))] {
    NSGradient(colors: [c, c.withAlphaComponent(0)])!
        .draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: r, options: [])
}

// The app window, large, coming in from the right and running off the edge.
let winW: CGFloat = 700, winH = winW * hero.size.height / hero.size.width
let win = NSRect(x: 560, y: (H - winH) / 2 - 10, width: winW, height: winH)
let winPath = NSBezierPath(roundedRect: win, xRadius: 14, yRadius: 14)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowOffset = NSSize(width: 0, height: -24)
shadow.shadowBlurRadius = 60
shadow.shadowColor = rgb(0x2A1D4D, 0.45)
shadow.set()
rgb(0x2B2150).setFill()
winPath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
winPath.addClip()
hero.draw(in: win)
NSGraphicsContext.restoreGraphicsState()

// Left column: icon and wordmark, the headline, then the apps.
let left: CGFloat = 64
icon.draw(in: NSRect(x: left - 6, y: H - 64 - 66, width: 66, height: 66))
let word = NSMutableAttributedString(string: "aiaccounts", attributes: [
    .font: NSFont.systemFont(ofSize: 30, weight: .bold), .foregroundColor: rgb(0x17141F), .kern: -0.6])
word.append(NSAttributedString(string: ".app", attributes: [
    .font: NSFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: rgb(0x5B62E0), .kern: -0.6]))
word.draw(at: NSPoint(x: left + 72, y: H - 64 - 48))

let para = NSMutableParagraphStyle()
para.lineHeightMultiple = 0.92
let headline = NSAttributedString(string: "Every AI account, side by side.", attributes: [
    .font: NSFont.systemFont(ofSize: 58, weight: .bold), .foregroundColor: rgb(0x17141F), .kern: -2.2, .paragraphStyle: para])
headline.draw(with: NSRect(x: left, y: 250, width: 470, height: 200), options: [.usesLineFragmentOrigin])

let sub = NSAttributedString(string: "Personal and work Claude, ChatGPT, Cursor, Kimi and more, open at once on your Mac.", attributes: [
    .font: NSFont.systemFont(ofSize: 22, weight: .regular), .foregroundColor: rgb(0x5C5868)])
sub.draw(with: NSRect(x: left, y: 150, width: 460, height: 90), options: [.usesLineFragmentOrigin])

let tag = NSAttributedString(string: "Free  ·  Open source  ·  macOS 14+", attributes: [
    .font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: rgb(0x8A8594)])
tag.draw(at: NSPoint(x: left, y: 44))

NSGraphicsContext.restoreGraphicsState()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
print("wrote \(args[3])")
