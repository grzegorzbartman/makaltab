import AppKit

/// The menu bar icon: version, update status and Quit. Nothing else belongs here.
///
/// Update status works like makaron's update_check.sh: `git fetch --tags` in the install checkout
/// (~/.local/share/makaltab), then compare HEAD with the newest vX.Y.Z tag. git runs off the main thread;
/// this is the only background work in the app, and results come back on the main thread.
final class Menu: NSObject, NSMenuDelegate {
    private enum Status { case checking, upToDate, available(String), devBuild, failed }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let versionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let updateItem = NSMenuItem(title: "", action: #selector(runUpdate), keyEquivalent: "")
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    private static let checkout = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/makaltab")
    private var status = Status.checking
    private var checking = false

    override init() {
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        versionItem.isEnabled = false
        updateItem.target = self
        menu.addItem(versionItem)
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Makaltab", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        render()
        check()
        Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.check()
        }
    }

    func menuWillOpen(_ menu: NSMenu) { check() }

    private func render() {
        let available: String? = if case .available(let tag) = status { tag } else { nil }
        item.button?.image = NSImage(systemSymbolName: available == nil ? "rectangle.stack" : "arrow.down.circle",
                                     accessibilityDescription: "Makaltab")
        switch status {
        case .checking: versionItem.title = "Makaltab \(version)"; updateItem.title = "Checking for updates…"
        case .upToDate: versionItem.title = "Makaltab \(version)"; updateItem.title = "Up to date"
        case .available(let tag): versionItem.title = "Makaltab \(version)"; updateItem.title = "Update to \(tag)…"
        case .devBuild: versionItem.title = "Makaltab \(version) (not installed with install.sh)"; updateItem.title = "Updates: n/a"
        case .failed: versionItem.title = "Makaltab \(version)"; updateItem.title = "Couldn't check for updates"
        }
        updateItem.isEnabled = available != nil
    }

    private func check() {
        guard !checking else { return }
        checking = true
        DispatchQueue.global(qos: .utility).async {
            let result = Menu.compute()
            DispatchQueue.main.async { [self] in
                checking = false
                // nil: offline or git failed. Keep a known answer; only replace "Checking…".
                if let result { status = result } else if case .checking = status { status = .failed }
                render()
            }
        }
    }

    private static func compute() -> Status? {
        guard FileManager.default.fileExists(atPath: checkout.appendingPathComponent(".git").path) else { return .devBuild }
        guard git("fetch", "-q", "--tags", "--force", "origin") != nil,
              let tags = git("tag", "-l", "v*") else { return nil }
        let releases = tags.split(separator: "\n").map(String.init)
            .filter { $0.range(of: #"^v\d+\.\d+\.\d+$"#, options: .regularExpression) != nil }
        guard let latest = releases.max(by: { $0.compare($1, options: .numeric) == .orderedAscending }) else { return .upToDate }
        guard let head = git("rev-parse", "HEAD"), let target = git("rev-parse", "refs/tags/\(latest)^{commit}") else { return nil }
        return head == target ? .upToDate : .available(latest)
    }

    private static func git(_ args: String...) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", checkout.path] + args
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Opens makaltab-update in Terminal so the user sees the progress (it rebuilds and restarts the app).
    @objc private func runUpdate() {
        let script = Menu.checkout.appendingPathComponent("bin/makaltab-update")
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }
}
