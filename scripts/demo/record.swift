// Captures one app's window to numbered PNGs with ScreenCaptureKit, whatever is on
// top of it, for scripts/screenshots.sh's GIF.
//   record <pid> <seconds> <out dir>             frames for the GIF, 1x
//   record <pid> 0 <out.png> [smallest]           one 2x still; "smallest" picks a sheet over its window (hidden helper windows on other layers are skipped)
import AppKit
import ScreenCaptureKit

_ = NSApplication.shared // ScreenCaptureKit needs a window server connection
let pid = pid_t(CommandLine.arguments[1])!
let seconds = Double(CommandLine.arguments[2])!
let dir = URL(fileURLWithPath: CommandLine.arguments[3])
let still = seconds == 0
let smallest = CommandLine.arguments.count > 4 && CommandLine.arguments[4] == "smallest"

let done = DispatchSemaphore(value: 0)
Task {
    defer { done.signal() }
    do {
        var window: SCWindow?
        for _ in 0..<60 {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            let mine = content.windows.filter { $0.owningApplication?.processID == pid && $0.isOnScreen && (smallest || $0.windowLayer == 0) && $0.frame.height > 100 }
            window = smallest ? mine.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height } : mine.first
            if window != nil { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        guard let window else { print("no window"); return }
        let config = SCStreamConfiguration()
        let filter: SCContentFilter
        if smallest, let display = try await SCShareableContent.current.displays.first(where: { $0.frame.contains(window.frame.origin) }) {
            // A sheet captured on its own comes out drawn over its parent window, so
            // take the display with only the sheet on it and crop to the sheet.
            filter = SCContentFilter(display: display, including: [window])
            config.sourceRect = window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        } else {
            filter = SCContentFilter(desktopIndependentWindow: window)
        }
        let scale: CGFloat = still ? 2 : 1
        config.width = Int(window.frame.width * scale)
        config.height = Int(window.frame.height * scale)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        if still {
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: dir)
            return
        }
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
