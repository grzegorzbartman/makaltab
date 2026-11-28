import AppKit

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

    func scheduleShow(_ windows: [WindowInfo], selected: Int) {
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
        let screen = Panel.screenContaining(list.windows[0])
        let visible = screen.visibleFrame
        let usableWidth = visible.width * Panel.comfortableWidth(screen)
        let width = min(max(list.contentWidth() + 2 * Config.panelPadding, usableWidth * Config.minUsableWidthShare),
                        usableWidth * Config.maxUsableWidthShare)
        list.visibleRows = max(1, min(list.windows.count,
            Int((screen.frame.height * Config.maxScreenHeightShare - 2 * Config.panelPadding) / ListView.rowHeight)))
        let height = CGFloat(list.visibleRows) * ListView.rowHeight + 2 * Config.panelPadding
        let frame = NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
        panel.setFrame(frame.integral, display: false)
        list.frame = NSRect(origin: .zero, size: panel.frame.size)
        list.scrollToSelection()
        list.needsDisplay = true
        panel.orderFrontRegardless()
    }

    private static func screenContaining(_ window: WindowInfo) -> NSScreen {
        let primary = NSScreen.screens[0]
        // CGWindowList bounds start at the top-left of the primary screen; NSScreen frames at its bottom-left.
        let center = NSPoint(x: window.cgBounds.midX, y: primary.frame.height - window.cgBounds.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? primary
    }

    private static func comfortableWidth(_ screen: NSScreen) -> CGFloat {
        let share = Config.usableScreenWidthShare
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return share.upperBound }
        let millimeters = CGDisplayScreenSize(id).width
        guard millimeters > 0 else { return share.upperBound }
        return min(share.upperBound, max(share.lowerBound, Config.readableWidthMillimeters / millimeters))
    }
}

private final class ListView: NSView {
    static let rowHeight = Config.iconSize + 2 * Config.rowPadding
    static let font = NSFont.systemFont(ofSize: Config.fontSize)
    static let lineHeight = ceil(font.boundingRectForFont.height)

    var windows: [WindowInfo] = []
    var selected = 0
    var visibleRows = 1
    var onPick: (Int) -> Void = { _ in }
    private var firstRow = 0

    private let titleAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        return [.font: ListView.font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
    }()

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func contentWidth() -> CGFloat {
        let widest = windows.map { ($0.title as NSString).size(withAttributes: titleAttributes).width }.max() ?? 0
        return widest + Config.iconSize + Config.iconTitleSpacing + 2 * Config.rowPadding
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
            let iconRect = NSRect(x: row.minX + Config.rowPadding, y: row.midY - Config.iconSize / 2,
                                  width: Config.iconSize, height: Config.iconSize)
            windows[index].icon?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1,
                                      respectFlipped: true, hints: nil)
            let textX = iconRect.maxX + Config.iconTitleSpacing
            let textRect = NSRect(x: textX, y: row.midY - ListView.lineHeight / 2,
                                  width: row.maxX - Config.rowPadding - textX, height: ListView.lineHeight)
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
