// Turns numbered window captures into a looping GIF with ImageIO.
//   gif <out.gif> <width> <frame.png>...   (each name ends in _<milliseconds>.png)
import AppKit
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[1]), width = Int(args[2])!
let frames = args.dropFirst(3).sorted()
func ms(_ path: String) -> Int { Int(path.split(separator: "_").last!.dropLast(4))! }

guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { exit(1) }
CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
for (i, path) in frames.enumerated() {
    guard let src = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
    let height = Int(Double(src.height) * Double(width) / Double(src.width))
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(src, in: CGRect(x: 0, y: 0, width: width, height: height))
    let next = i + 1 < frames.count ? ms(frames[i + 1]) : ms(path) + 1800 // hold the last frame
    let delay = Double(max(next - ms(path), 20)) / 1000
    CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: delay, kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
}
CGImageDestinationFinalize(dest)
