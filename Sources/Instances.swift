import AppKit

/// Finds which accounts are running, from the data folder each app was given.
enum Instances {
    /// Running apps keyed by data folder path; a personal one is keyed by its app's
    /// usual folder.
    static func running() -> [String: NSRunningApplication] {
        var out: [String: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            guard let provider = Provider.with(bundleID: app.bundleIdentifier),
                  let separation = provider.separation,
                  let usual = provider.data(for: Launcher.personalName) else { continue }
            let dir = separation.dataFolder(in: arguments(of: app.processIdentifier) ?? [])
            let key = URL(fileURLWithPath: dir ?? usual.path).standardizedFileURL.path
            out[key] = out[key] ?? app
        }
        return out
    }

    /// A process's arguments, from the kernel (KERN_PROCARGS2). Works for the
    /// signed-in user's own processes, which is all this needs.
    static func arguments(of pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return nil }
        let argc = buf.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        var i = 4
        while i < size, buf[i] != 0 { i += 1 } // the executable path
        while i < size, buf[i] == 0 { i += 1 } // its padding
        var args: [String] = []
        while args.count < argc, i < size {
            let start = i
            while i < size, buf[i] != 0 { i += 1 }
            args.append(String(decoding: buf[start..<i], as: UTF8.self))
            i += 1
        }
        return args
    }
}
