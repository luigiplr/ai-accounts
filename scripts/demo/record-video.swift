// Records one app's window to an H.264 MP4 at 2x with ScreenCaptureKit, whatever
// is on top of it, for the landing page.
//   record-video <pid> <seconds> <out.mp4>
import AppKit
import AVFoundation
import ScreenCaptureKit

_ = NSApplication.shared // ScreenCaptureKit needs a window server connection
let pid = pid_t(CommandLine.arguments[1])!
let seconds = Double(CommandLine.arguments[2])!
let out = URL(fileURLWithPath: CommandLine.arguments[3])
try? FileManager.default.removeItem(at: out)

final class Output: NSObject, SCStreamOutput, SCRecordingOutputDelegate {
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {}
}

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
        // Leave out the title bar strip: while a window is recorded, macOS draws a
        // recording badge where its traffic lights are.
        let top: CGFloat = 30
        config.sourceRect = CGRect(x: 0, y: top, width: window.frame.width, height: window.frame.height - top)
        config.width = Int(window.frame.width * 2)
        config.height = Int((window.frame.height - top) * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.queueDepth = 6

        let recording = SCRecordingOutputConfiguration()
        recording.outputURL = out
        recording.outputFileType = .mp4
        recording.videoCodecType = .h264
        let output = Output()
        let recorder = SCRecordingOutput(configuration: recording, delegate: output)
        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: .global())
        try stream.addRecordingOutput(recorder)
        try await stream.startCapture()
        try await Task.sleep(for: .seconds(seconds))
        try await stream.stopCapture()
        try await Task.sleep(for: .milliseconds(500)) // let the file finish
    } catch {
        print("recording failed: \(error)")
    }
}
done.wait()
