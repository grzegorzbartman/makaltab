import AppKit
import Carbon.HIToolbox

/// ⌘⇥ through a session event tap. While ⌘ is held, ⇥ / ⇧⇥ / ⎋ / ↩ / arrows are ours;
/// every other key passes through untouched. Releasing ⌘ commits.
/// The callbacks run on the next main-queue turn, never inside the tap: the tap sees every key press on the
/// system, and listing or focusing windows (AX calls) must not hold it up.
final class Hotkey {
    var onStart: (_ backwards: Bool) -> Void = { _ in }
    var onMove: (_ delta: Int) -> Void = { _ in }
    var onCommit: () -> Void = {}
    var onCancel: () -> Void = {}

    private var tap: CFMachPort?
    private var active = false

    func start() -> Bool {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                let hotkey = Unmanaged<Hotkey>.fromOpaque(refcon!).takeUnretainedValue()
                return hotkey.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// Ends the session without a commit (e.g. a row was clicked), so releasing ⌘ does nothing more.
    func endSession() { active = false }

    private func emit(_ action: @escaping () -> Void) { DispatchQueue.main.async(execute: action) }

    /// Returns true when the event is swallowed.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .flagsChanged:
            if active && !event.flags.contains(.maskCommand) {
                active = false
                emit(onCommit)
            }
            return false
        case .keyDown:
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let shift = event.flags.contains(.maskShift)
            if code == kVK_Tab && event.flags.contains(.maskCommand) {
                if active { emit { [onMove] in onMove(shift ? -1 : 1) } } else { active = true; emit { [onStart] in onStart(shift) } }
                return true
            }
            guard active else { return false }
            switch code {
            case kVK_Escape: active = false; emit(onCancel); return true
            case kVK_Return, kVK_ANSI_KeypadEnter: active = false; emit(onCommit); return true
            case kVK_UpArrow, kVK_LeftArrow: emit { [onMove] in onMove(-1) }; return true
            case kVK_DownArrow, kVK_RightArrow: emit { [onMove] in onMove(1) }; return true
            default: return false
            }
        default:
            return false
        }
    }
}
