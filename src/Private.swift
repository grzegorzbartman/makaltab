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
