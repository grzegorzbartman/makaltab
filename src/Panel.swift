import AppKit

/// The switcher: a non-activating panel with one row per window (icon + title).
final class Panel {
    var onPick: (Int) -> Void = { _ in }

    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private let list = ListView()
    private var pending: DispatchWorkItem?

    init() {
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = Config.panelCornerRadius
        background.layer?.masksToBounds = true
        background.addSubview(list)
        panel.contentView = background
        list.onPick = { [unowned self] in onPick($0) }
    }

    /// Shows the panel after `Config.showDelay`, so a quick ⌘⇥ never flashes it.
    func show(_ windows: [WindowInfo], selected: Int) {
        pending?.cancel()
        list.windows = windows
        list.selected = selected
        let work = DispatchWorkItem { [unowned self] in present() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.showDelay, execute: work)
    }

    func select(_ index: Int) {
        list.selected = index
        list.scrollToSelection()
        list.needsDisplay = true
    }

    func hide() {
        pending?.cancel()
        pending = nil
        panel.orderOut(nil)
    }

    private func present() {
        let screen = Panel.activeScreen(list.windows.first)
        let visible = screen.visibleFrame
        let usableWidth = visible.width * Panel.comfortableWidth(screen)
        let width = min(max(list.contentWidth() + 2 * Config.panelPadding, usableWidth * Config.minWidthRatio),
                        usableWidth * Config.maxWidthRatio)
        list.visibleRows = max(1, min(list.windows.count,
            Int((screen.frame.height * Config.maxHeightRatio - 2 * Config.panelPadding) / ListView.rowHeight)))
        let height = CGFloat(list.visibleRows) * ListView.rowHeight + 2 * Config.panelPadding
        let frame = NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
        panel.setFrame(frame.integral, display: false)
        list.frame = NSRect(origin: .zero, size: panel.frame.size)
        list.scrollToSelection()
        list.needsDisplay = true
        panel.orderFrontRegardless()
    }

    /// The screen holding the frontmost window, like AltTab's "Active screen".
    private static func activeScreen(_ window: WindowInfo?) -> NSScreen {
        guard let window, let primary = NSScreen.screens.first else { return NSScreen.main ?? NSScreen.screens[0] }
        let center = NSPoint(x: window.bounds.midX, y: primary.frame.height - window.bounds.midY) // CG → AppKit
        return NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main ?? primary
    }

    /// AltTab's width rule: big screens get a narrower share so the panel stays readable.
    private static func comfortableWidth(_ screen: NSScreen) -> CGFloat {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return 0.9 }
        let millimeters = CGDisplayScreenSize(id).width
        return millimeters > 0 ? min(0.9, max(0.45, 600 / millimeters)) : 0.9
    }
}

private final class ListView: NSView {
    static let rowHeight = Config.iconSize + 2 * Config.rowInset

    var windows: [WindowInfo] = []
    var selected = 0
    var visibleRows = 1
    var onPick: (Int) -> Void = { _ in }
    private var firstRow = 0

    private let titleAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        return [.font: NSFont.systemFont(ofSize: Config.fontSize), .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
    }()

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func contentWidth() -> CGFloat {
        let widest = windows.map { ($0.title as NSString).size(withAttributes: titleAttributes).width }.max() ?? 0
        return widest + Config.iconSize + Config.iconTitleSpacing + 2 * Config.rowInset
    }

    func scrollToSelection() {
        if selected < firstRow { firstRow = selected }
        if selected >= firstRow + visibleRows { firstRow = selected - visibleRows + 1 }
        firstRow = max(0, min(firstRow, windows.count - visibleRows))
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        for index in firstRow..<min(windows.count, firstRow + visibleRows) {
            let row = rowRect(index)
            if index == selected {
                let path = NSBezierPath(roundedRect: row.insetBy(dx: Config.highlightBorder / 2, dy: Config.highlightBorder / 2),
                                        xRadius: Config.rowCornerRadius, yRadius: Config.rowCornerRadius)
                accent.withAlphaComponent(Config.highlightAlpha).setFill()
                path.fill()
                accent.setStroke()
                path.lineWidth = Config.highlightBorder
                path.stroke()
            }
            let iconRect = NSRect(x: row.minX + Config.rowInset, y: row.midY - Config.iconSize / 2,
                                  width: Config.iconSize, height: Config.iconSize)
            windows[index].icon?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1,
                                      respectFlipped: true, hints: nil)
            let textX = iconRect.maxX + Config.iconTitleSpacing
            let lineHeight = ceil(NSFont.systemFont(ofSize: Config.fontSize).boundingRectForFont.height)
            let textRect = NSRect(x: textX, y: row.midY - lineHeight / 2,
                                  width: row.maxX - Config.rowInset - textX, height: lineHeight)
            (windows[index].title as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                                    attributes: titleAttributes)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = (firstRow..<min(windows.count, firstRow + visibleRows)).first(where: { rowRect($0).contains(point) }) {
            onPick(index)
        }
    }

    private func rowRect(_ index: Int) -> NSRect {
        NSRect(x: Config.panelPadding, y: Config.panelPadding + CGFloat(index - firstRow) * ListView.rowHeight,
               width: bounds.width - 2 * Config.panelPadding, height: ListView.rowHeight)
    }
}
