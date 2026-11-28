import AppKit

struct WindowInfo {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let icon: NSImage?
    let cgBounds: CGRect
    let element: AXUIElement?
    var desktop: Int? = nil
}

enum Windows {
    private struct Candidate {
        let id: CGWindowID
        let pid: pid_t
        let app: NSRunningApplication?
        let ownerName: String?
        let bounds: CGRect
        let onScreen: Bool
    }

    // CGWindowList returns windows front to back, which is most recently used first on one Space. Minimized,
    // hidden (⌘H) and fullscreen windows on other Spaces are not on screen, so they drop out.
    static func list(allSpaces: Bool) -> [WindowInfo] {
        let options: CGWindowListOption = allSpaces ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let candidates = raw.compactMap(candidate)
        let onOtherSpaces = windowsOrderedInOnNormalSpaces(candidates.filter { !$0.onScreen }.map(\.id))
        let trusted = AXIsProcessTrusted()
        var axByPid: [pid_t: [CGWindowID: AXUIElement]] = [:]
        var current: [WindowInfo] = []
        let otherCandidates = candidates.filter { !$0.onScreen && onOtherSpaces.contains($0.id) }
        let otherElements = trusted ? otherSpaceElements(otherCandidates) : [:]
        var other = otherCandidates.map { c in
            let appName = c.app?.localizedName ?? c.ownerName ?? "?"
            let element = otherElements[c.id]
            let title = element.flatMap { string($0, kAXTitleAttribute) } ?? ""
            return WindowInfo(id: c.id, pid: c.pid, appName: appName, title: title.isEmpty ? appName : title,
                              icon: c.app?.icon, cgBounds: c.bounds, element: element)
        }
        for c in candidates where c.onScreen {
            let appName = c.app?.localizedName ?? c.ownerName ?? "?"
            let byId = axByPid[c.pid] ?? axWindows(c.pid)
            axByPid[c.pid] = byId
            let element = byId[c.id]
            let isAppWindow = element != nil || !trusted
            guard isAppWindow else { continue }
            if let element, bool(element, "AXFullScreen") { continue }
            let title = element.flatMap { string($0, kAXTitleAttribute) } ?? ""
            current.append(WindowInfo(id: c.id, pid: c.pid, appName: appName, title: title.isEmpty ? appName : title,
                                      icon: c.app?.icon, cgBounds: c.bounds, element: element))
        }
        guard allSpaces else { return current }
        let desktops = desktopNumbersBySpace()
        let currentDesktop = desktops[activeSpace()]
        for i in current.indices { current[i].desktop = currentDesktop }
        for i in other.indices { other[i].desktop = space(of: other[i].id).flatMap { desktops[$0] } }
        let byDesktop = other.enumerated().sorted { ($0.element.desktop ?? .max, $0.offset) < ($1.element.desktop ?? .max, $1.offset) }
        return current + byDesktop.map(\.element)
    }

    static func warmUp() { _ = list(allSpaces: Settings.showAllSpaces) }

    private static var otherSpaceCache: [CGWindowID: AXUIElement] = [:]
    private static var otherSpaceMisses: Set<CGWindowID> = []

    // The brute-force lookup costs up to its budget per app, so each window is looked up once and remembered
    // for as long as it stays on another Space.
    private static func otherSpaceElements(_ candidates: [Candidate]) -> [CGWindowID: AXUIElement] {
        let wids = Set(candidates.map(\.id))
        otherSpaceCache = otherSpaceCache.filter { wids.contains($0.key) }
        otherSpaceMisses.formIntersection(wids)
        let missing = candidates.filter { otherSpaceCache[$0.id] == nil && !otherSpaceMisses.contains($0.id) }
        for (pid, group) in Dictionary(grouping: missing, by: \.pid) {
            let wanted = Set(group.map(\.id))
            let found = axWindowsByBruteForce(pid: pid, wids: wanted)
            otherSpaceCache.merge(found) { _, new in new }
            otherSpaceMisses.formUnion(wanted.subtracting(found.keys))
        }
        return otherSpaceCache
    }

    static func focus(_ window: WindowInfo) {
        guard let element = window.element ?? axWindowsByBruteForce(pid: window.pid, wids: [window.id])[window.id] else { return }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(window.pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: window.pid)?.activate()
    }

    private static func candidate(_ w: [String: Any]) -> Candidate? {
        guard (w[kCGWindowLayer as String] as? Int) == 0,
              let id = w[kCGWindowNumber as String] as? CGWindowID,
              let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
              (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
              let boundsDict = w[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: boundsDict),
              bounds.width >= 50, bounds.height >= 50
        else { return nil }
        let app = NSRunningApplication(processIdentifier: pid)
        guard app?.activationPolicy == .regular else { return nil }
        return Candidate(id: id, pid: pid, app: app, ownerName: w[kCGWindowOwnerName as String] as? String,
                         bounds: bounds, onScreen: w[kCGWindowIsOnscreen as String] as? Bool ?? false)
    }

    private static func axWindows(_ pid: pid_t) -> [CGWindowID: AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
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
