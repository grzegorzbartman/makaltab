import ApplicationServices

// Private macOS symbols. Keep this list short; each one is also used by AltTab, AeroSpace and yabai.

/// CGWindowID of an AX window element.
@_silgen_name("_AXUIElementGetWindow") @discardableResult
func _AXUIElementGetWindow(_ element: AXUIElement, _ wid: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Turns a system symbolic hotkey on or off. 1 = ⌘⇥, 2 = ⌘⇧⇥ (the Dock's app switcher).
/// The change outlives the process, so it must always be switched back on when we exit.
@_silgen_name("CGSSetSymbolicHotKeyEnabled") @discardableResult
func CGSSetSymbolicHotKeyEnabled(_ hotKey: Int, _ isEnabled: Bool) -> CGError

func setSystemCommandTab(enabled: Bool) {
    CGSSetSymbolicHotKeyEnabled(1, enabled)
    CGSSetSymbolicHotKeyEnabled(2, enabled)
}
