import AppKit

struct WindowInfo {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let icon: NSImage?
    let bounds: CGRect // CoreGraphics coordinates: origin top-left of the main screen
    let element: AXUIElement?
}

enum Windows {
    /// Normal, visible windows on the current Space, front to back (≈ most recently used).
    /// Minimized, hidden (⌘H) and fullscreen windows on other Spaces are not "on screen", so they drop out here.
    static func list() -> [WindowInfo] {
        let me = getpid()
        let trusted = AXIsProcessTrusted()
        guard let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        var axByPid: [pid_t: [CGWindowID: AXUIElement]] = [:]
        var result: [WindowInfo] = []
        for w in raw {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 50, bounds.height >= 50
            else { continue }
            let app = NSRunningApplication(processIdentifier: pid)
            guard app?.activationPolicy == .regular else { continue }
            let byId = axByPid[pid] ?? axWindows(pid)
            axByPid[pid] = byId
            let element = byId[id]
            // With AX access, a window AX does not know about is not a real app window (overlays, helpers).
            if trusted && element == nil { continue }
            if let element, bool(element, "AXFullScreen") { continue }
            let appName = app?.localizedName ?? (w[kCGWindowOwnerName as String] as? String) ?? "?"
            let title = element.flatMap { string($0, kAXTitleAttribute) } ?? ""
            result.append(WindowInfo(id: id, pid: pid, appName: appName, title: title.isEmpty ? appName : title,
                                     icon: app?.icon, bounds: bounds, element: element))
        }
        return result
    }

    static func focus(_ window: WindowInfo) {
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if let element = window.element {
            AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        }
        NSRunningApplication(processIdentifier: window.pid)?.activate()
    }

    private static func axWindows(_ pid: pid_t) -> [CGWindowID: AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1) // a hung app must not freeze the switcher
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return [:] }
        var map: [CGWindowID: AXUIElement] = [:]
        for element in elements {
            var wid: CGWindowID = 0
            if _AXUIElementGetWindow(element, &wid) == .success { map[wid] = element }
        }
        return map
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func bool(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }
}
