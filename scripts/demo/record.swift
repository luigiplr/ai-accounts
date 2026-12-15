// Captures one app's window to numbered PNGs with ScreenCaptureKit, whatever is on
// top of it, for scripts/screenshots.sh's GIF.
//   record <pid> <seconds> <out dir>
import AppKit
import ScreenCaptureKit

_ = NSApplication.shared // ScreenCaptureKit needs a window server connection
let pid = pid_t(CommandLine.arguments[1])!
let seconds = Double(CommandLine.arguments[2])!
let dir = URL(fileURLWithPath: CommandLine.arguments[3])

let done = DispatchSemaphore(value: 0)
Task {
    defer { done.signal() }
    do {
        var window: SCWindow?
        for _ in 0..<20 {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            window = content.windows.first { $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.height > 100 }
            if window != nil { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        guard let window else { print("no window"); return }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width)
        config.height = Int(window.frame.height)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let start = Date()
        while Date().timeIntervalSince(start) < seconds {
            let t = Int(Date().timeIntervalSince(start) * 1000)
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            let rep = NSBitmapImageRep(cgImage: image)
            try rep.representation(using: .png, properties: [:])!
                .write(to: dir.appending(path: String(format: "f_%06d.png", t)))
        }
    } catch {
        print("capture failed: \(error)")
    }
}
done.wait()
