import AppKit

// makaltab: hold ⌘, press ⇥ to pick a window, release ⌘ to focus it.
//   Makaltab --list      print the window list and exit (debugging)
//   Makaltab --restore   switch the system ⌘⇥ back on and exit (after a crash)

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

let args = CommandLine.arguments
if args.contains("--restore") {
    setSystemCommandTab(enabled: true)
    print("system ⌘⇥ enabled")
    exit(0)
}
if args.contains("--list") {
    for run in 1...2 { // the first run pays one-time setup; the second shows the real per-⌘⇥ cost
        let start = Date()
        let windows = Windows.list()
        print("run \(run): AX trusted \(AXIsProcessTrusted()), \(windows.count) windows, \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        if run == 2 {
            for (i, w) in windows.enumerated() { print("  \(i). [\(w.appName)] \(w.title)") }
        }
    }
    exit(0)
}

// Always give the system ⌘⇥ back, however we exit.
atexit { setSystemCommandTab(enabled: true) }
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig) { _ in setSystemCommandTab(enabled: true); exit(0) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Menu bar icon: its only job is a way to quit. Quitting exits normally, so atexit gives ⌘⇥ back.
let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
statusItem.button?.image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Makaltab")
statusItem.menu = {
    let menu = NSMenu()
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    menu.addItem(withTitle: "Makaltab \(version)", action: nil, keyEquivalent: "").isEnabled = false
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit Makaltab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    return menu
}()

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
    selected = backwards ? windows.count - 1 : min(1, windows.count - 1)
    panel.show(windows, selected: selected)
}
hotkey.onMove = { delta in
    guard !windows.isEmpty else { return }
    selected = (selected + delta + windows.count) % windows.count
    panel.select(selected)
}
hotkey.onCommit = focusSelected
hotkey.onCancel = { panel.hide() }
panel.onPick = { index in
    hotkey.endSession()
    selected = index
    focusSelected()
}

func startTap() {
    guard hotkey.start() else { log("event tap could not be created"); exit(1) }
    setSystemCommandTab(enabled: false)
    _ = Windows.list() // warm-up: the first call costs ~350 ms, later ones a few ms
    log("ready")
}

// The system Accessibility prompt is the only permission dialog; we poll until it is granted.
if AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) {
    startTap()
} else {
    log("waiting for Accessibility permission")
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
        guard AXIsProcessTrusted() else { return }
        timer.invalidate()
        startTap()
    }
}

app.run()
