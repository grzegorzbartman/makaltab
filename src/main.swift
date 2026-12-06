import AppKit

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Makaltab.log")

func log(_ message: String) {
    let line = "\(Date().formatted(.iso8601)) \(message)\n"
    FileHandle.standardError.write(Data(line.utf8))
    if let handle = try? FileHandle(forWritingTo: logURL) {
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        try? handle.close()
    } else {
        try? line.write(to: logURL, atomically: false, encoding: .utf8)
    }
}

// A hung app must not freeze the switcher. Set on the system-wide element, the timeout applies to every AX
// call (apps and their windows); the default is 6 s.
AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.1)

let args = CommandLine.arguments
if args.contains("--restore") {
    setSystemCommandTab(enabled: true)
    print("system ⌘⇥ enabled")
    exit(0)
}
if args.contains("--list") {
    var options = ListOptions()
    options.allSpaces = options.allSpaces || args.contains("--all-spaces")
    options.minimized = options.minimized || args.contains("--minimized")
    options.windowless = options.windowless || args.contains("--windowless")
    for pass in ["cold", "warm"] {
        let start = Date()
        let windows = Windows.list(options)
        print("\(pass): AX trusted \(AXIsProcessTrusted()), \(windows.count) windows, \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        if pass == "warm" {
            for (i, w) in windows.enumerated() { print("  \(i). \(w.kind) \(w.desktop.map { "Desktop \($0) " } ?? "")[\(w.appName)] \(w.title)") }
        }
    }
    exit(0)
}

func restoreCommandTabOnAnyExit() {
    atexit { setSystemCommandTab(enabled: true) }
    for sig in [SIGTERM, SIGINT, SIGHUP] {
        signal(sig) { _ in setSystemCommandTab(enabled: true); exit(0) }
    }
}
restoreCommandTabOnAnyExit()

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let menu = Menu()
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil,
                                                  queue: .main) { _ in Windows.noteFrontmostWindow() }
let hotkey = Hotkey()
let panel = Panel()
var windows: [WindowInfo] = []
var selected = 0

func focusSelected() {
    panel.hide()
    guard windows.indices.contains(selected) else { return }
    Windows.focus(windows[selected])
}

hotkey.onStart = { backwards in
    windows = Windows.list()
    guard !windows.isEmpty else { return }
    selected = backwards ? windows.count - 1 : Windows.previousWindowIndex(in: windows) ?? 0
    panel.scheduleShow(windows, selected: selected)
}
hotkey.onMove = { delta in
    guard !windows.isEmpty else { return }
    selected = (selected + delta + windows.count) % windows.count
    panel.select(selected)
}
hotkey.onCommit = focusSelected
hotkey.onCancel = { panel.hide() }
panel.onPick = { index in
    hotkey.endSessionWithoutCommit()
    selected = index
    focusSelected()
}

func startTap() {
    guard hotkey.start() else { log("event tap could not be created"); exit(1) }
    setSystemCommandTab(enabled: false)
    Windows.warmUp()
    log("ready")
}

func waitForAccessibility(then start: @escaping () -> Void) {
    if AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) { return start() }
    log("waiting for Accessibility permission")
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
        guard AXIsProcessTrusted() else { return }
        timer.invalidate()
        start()
    }
}
waitForAccessibility(then: startTap)

app.run()
