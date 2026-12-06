import ApplicationServices

@_silgen_name("_AXUIElementGetWindow") @discardableResult
func _AXUIElementGetWindow(_ element: AXUIElement, _ wid: UnsafeMutablePointer<CGWindowID>) -> AXError

// The enabled state outlives the process, so every exit path must switch ⌘⇥ back on.
@_silgen_name("CGSSetSymbolicHotKeyEnabled") @discardableResult
func CGSSetSymbolicHotKeyEnabled(_ hotKey: Int, _ isEnabled: Bool) -> CGError

private let commandTabHotKey = 1
private let commandShiftTabHotKey = 2

func setSystemCommandTab(enabled: Bool) {
    CGSSetSymbolicHotKeyEnabled(commandTabHotKey, enabled)
    CGSSetSymbolicHotKeyEnabled(commandShiftTabHotKey, enabled)
}

@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> Int32
@_silgen_name("SLSWindowQueryWindows") private func SLSWindowQueryWindows(_ cid: Int32, _ windows: CFArray, _ options: Int32) -> Unmanaged<CFTypeRef>
@_silgen_name("SLSWindowQueryResultCopyWindows") private func SLSWindowQueryResultCopyWindows(_ query: CFTypeRef) -> Unmanaged<CFTypeRef>
@_silgen_name("SLSWindowIteratorAdvance") private func SLSWindowIteratorAdvance(_ iterator: CFTypeRef) -> Bool
@_silgen_name("SLSWindowIteratorGetWindowID") private func SLSWindowIteratorGetWindowID(_ iterator: CFTypeRef) -> CGWindowID
@_silgen_name("SLSWindowIteratorGetAttributes") private func SLSWindowIteratorGetAttributes(_ iterator: CFTypeRef) -> UInt64
@_silgen_name("SLSWindowIteratorGetTags") private func SLSWindowIteratorGetTags(_ iterator: CFTypeRef) -> UInt64
@_silgen_name("SLSWindowIteratorGetSpaceTypeMask") private func SLSWindowIteratorGetSpaceTypeMask(_ iterator: CFTypeRef) -> UInt64

@_silgen_name("CGSCopySpacesForWindows") private func CGSCopySpacesForWindows(_ cid: Int32, _ mask: Int32, _ wids: CFArray) -> CFArray?
@_silgen_name("CGSCopyManagedDisplaySpaces") private func CGSCopyManagedDisplaySpaces(_ cid: Int32) -> CFArray?

private let allSpacesMask: Int32 = 7
private let userDesktopType = 0

// Mission Control numbers user desktops per display in the order CGSCopyManagedDisplaySpaces lists them.
func desktopNumbersBySpace() -> [Int: Int] {
    var numbers: [Int: Int] = [:]
    for display in CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? [] {
        let desktops = (display["Spaces"] as? [[String: Any]] ?? []).filter { $0["type"] as? Int == userDesktopType }
        for (index, desktop) in desktops.enumerated() {
            if let space = desktop["ManagedSpaceID"] as? Int { numbers[space] = index + 1 }
        }
    }
    return numbers
}

func space(of wid: CGWindowID) -> Int? {
    (CGSCopySpacesForWindows(CGSMainConnectionID(), allSpacesMask, [wid] as CFArray) as? [Int])?.first
}

// Measured on macOS 27.2.1: a window on another Space keeps this attribute bit, while minimized windows,
// hidden apps and inactive native tabs clear it. The space type bit marks a fullscreen Space. The minimized tag
// bit is AltTab's (WsWindowState), set only while a window sits in the Dock.
private let orderedInAttribute: UInt64 = 0x2
private let fullscreenSpaceType: UInt64 = 0x20
private let minimizedTag: UInt64 = 1 << 60

enum OffscreenState { case onOtherSpace, onFullscreenSpace, minimized }

func offscreenStates(_ wids: [CGWindowID]) -> [CGWindowID: OffscreenState] {
    guard !wids.isEmpty else { return [:] }
    let query = SLSWindowQueryWindows(CGSMainConnectionID(), wids as CFArray, 0).takeRetainedValue()
    let iterator = SLSWindowQueryResultCopyWindows(query).takeRetainedValue()
    var states: [CGWindowID: OffscreenState] = [:]
    while SLSWindowIteratorAdvance(iterator) {
        let wid = SLSWindowIteratorGetWindowID(iterator)
        if SLSWindowIteratorGetTags(iterator) & minimizedTag != 0 {
            states[wid] = .minimized
        } else if SLSWindowIteratorGetAttributes(iterator) & orderedInAttribute != 0 {
            let fullscreen = SLSWindowIteratorGetSpaceTypeMask(iterator) & fullscreenSpaceType != 0
            states[wid] = fullscreen ? .onFullscreenSpace : .onOtherSpace
        }
    }
    return states
}

@_silgen_name("_AXUIElementCreateWithRemoteToken")
private func _AXUIElementCreateWithRemoteToken(_ token: CFData) -> Unmanaged<AXUIElement>?

// kAXWindows lists current-Space windows only. An other-Space window's element is reachable by walking the
// app's element ids through a remote token (pid, 0, "coco", id), the way AltTab does it. A window's children
// report the same window id, so only the AXWindow role counts.
func axWindowsByBruteForce(pid: pid_t, wids: Set<CGWindowID>, budget: TimeInterval = 0.25) -> [CGWindowID: AXUIElement] {
    var found: [CGWindowID: AXUIElement] = [:]
    var token = Data(count: 20)
    token.withUnsafeMutableBytes { raw in
        raw.storeBytes(of: pid, toByteOffset: 0, as: pid_t.self)
        raw.storeBytes(of: Int32(0x636f636f), toByteOffset: 8, as: Int32.self)
    }
    let deadline = Date().addingTimeInterval(budget)
    var elementId: UInt64 = 0
    while Date() < deadline && found.count < wids.count {
        token.withUnsafeMutableBytes { $0.storeBytes(of: elementId, toByteOffset: 12, as: UInt64.self) }
        elementId += 1
        guard let element = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue() else { continue }
        var wid: CGWindowID = 0
        guard _AXUIElementGetWindow(element, &wid) == .success, wids.contains(wid), found[wid] == nil else { continue }
        var role: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
           role as? String == kAXWindowRole {
            found[wid] = element
        }
    }
    return found
}
