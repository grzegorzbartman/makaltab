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
        let maxViewportHeight = screen.frame.height * Config.maxScreenHeightShare - 2 * Config.panelPadding
        list.viewportHeight = min(list.contentHeight, maxViewportHeight)
        let height = list.viewportHeight + 2 * Config.panelPadding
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
    private enum Row {
        case header(String)
        case window(Int)

        var height: CGFloat {
            switch self {
            case .header: Config.headerHeight
            case .window: ListView.rowHeight
            }
        }

        var windowIndex: Int? { if case .window(let index) = self { index } else { nil } }
        var isHeader: Bool { windowIndex == nil }
    }

    static let rowHeight = Config.iconSize + 2 * Config.rowPadding
    static let font = NSFont.systemFont(ofSize: Config.fontSize)
    static let lineHeight = ceil(font.boundingRectForFont.height)

    var windows: [WindowInfo] = [] {
        didSet {
            rows = ListView.rows(for: windows)
            scrollY = 0
        }
    }
    var selected = 0
    var viewportHeight: CGFloat = 0
    var onPick: (Int) -> Void = { _ in }
    private var rows: [Row] = []
    private var scrollY: CGFloat = 0

    private let titleAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        return [.font: ListView.font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
    }()
    private let headerAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: Config.headerFontSize, weight: .semibold),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var contentHeight: CGFloat { rows.reduce(0) { $0 + $1.height } }

    private static func rows(for windows: [WindowInfo]) -> [Row] {
        let groups = Set(windows.map { $0.desktop ?? 0 })
        var rows: [Row] = []
        for (index, window) in windows.enumerated() {
            if groups.count > 1, index == 0 || windows[index - 1].desktop != window.desktop {
                rows.append(.header(window.desktop.map { "Desktop \($0)" } ?? "Other Desktop"))
            }
            rows.append(.window(index))
        }
        return rows
    }

    func contentWidth() -> CGFloat {
        let widest = windows.map { ($0.title as NSString).size(withAttributes: titleAttributes).width }.max() ?? 0
        return widest + Config.iconSize + Config.iconTitleSpacing + 2 * Config.rowPadding
    }

    func scrollToSelection() {
        guard let selectedRow = rows.firstIndex(where: { $0.windowIndex == selected }) else { return }
        let firstShown = selectedRow > 0 && rows[selectedRow - 1].isHeader ? selectedRow - 1 : selectedRow
        let top = rows[..<firstShown].reduce(0) { $0 + $1.height }
        let bottom = rows[...selectedRow].reduce(0) { $0 + $1.height }
        if top < scrollY { scrollY = top }
        if bottom > scrollY + viewportHeight { scrollY = bottom - viewportHeight }
        scrollY = max(0, min(scrollY, contentHeight - viewportHeight))
    }

    private func layoutRows() -> [(row: Row, rect: NSRect)] {
        var y = Config.panelPadding - scrollY
        return rows.map { row in
            defer { y += row.height }
            return (row, NSRect(x: Config.panelPadding, y: y, width: bounds.width - 2 * Config.panelPadding, height: row.height))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let viewport = NSRect(x: 0, y: Config.panelPadding, width: bounds.width, height: viewportHeight)
        NSBezierPath(rect: viewport).setClip()
        for (row, rect) in layoutRows() where rect.intersects(viewport) {
            switch row {
            case .header(let title): drawHeader(title, in: rect)
            case .window(let index): drawWindow(index, in: rect)
            }
        }
    }

    private func drawHeader(_ title: String, in rect: NSRect) {
        let size = (title as NSString).size(withAttributes: headerAttributes)
        let textX = rect.minX + Config.rowPadding
        (title as NSString).draw(at: NSPoint(x: textX, y: rect.midY - size.height / 2), withAttributes: headerAttributes)
        let lineX = textX + size.width + Config.iconTitleSpacing
        NSColor.separatorColor.setFill()
        NSRect(x: lineX, y: rect.midY, width: rect.maxX - Config.rowPadding - lineX, height: 1).fill()
    }

    private func drawWindow(_ index: Int, in row: NSRect) {
        if index == selected {
            let accent = NSColor.controlAccentColor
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

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = layoutRows().first(where: { $0.rect.contains(point) })?.row.windowIndex { onPick(index) }
    }
}
