import AppKit
import Carbon.HIToolbox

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
                return hotkey.swallows(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func endSessionWithoutCommit() { active = false }

    private func emitAfterTap(_ action: @escaping () -> Void) { DispatchQueue.main.async(execute: action) }

    private func swallows(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .flagsChanged:
            if active && !event.flags.contains(.maskCommand) {
                active = false
                emitAfterTap(onCommit)
            }
            return false
        case .keyDown:
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let shift = event.flags.contains(.maskShift)
            if code == kVK_Tab && event.flags.contains(.maskCommand) {
                if active {
                    emitAfterTap { [onMove] in onMove(shift ? -1 : 1) }
                } else {
                    active = true
                    emitAfterTap { [onStart] in onStart(shift) }
                }
                return true
            }
            guard active else { return false }
            switch code {
            case kVK_Escape: active = false; emitAfterTap(onCancel); return true
            case kVK_Return, kVK_ANSI_KeypadEnter: active = false; emitAfterTap(onCommit); return true
            case kVK_UpArrow, kVK_LeftArrow: emitAfterTap { [onMove] in onMove(-1) }; return true
            case kVK_DownArrow, kVK_RightArrow: emitAfterTap { [onMove] in onMove(1) }; return true
            default: return false
            }
        default:
            return false
        }
    }
}
