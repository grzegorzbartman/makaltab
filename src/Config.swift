import AppKit

enum Config {
    static let showDelay: TimeInterval = 0.1
    static let iconSize: CGFloat = 18
    static let fontSize: CGFloat = 13
    static let rowPadding: CGFloat = 7
    static let panelPadding: CGFloat = 18
    static let panelCornerRadius: CGFloat = 23
    static let rowCornerRadius: CGFloat = 10
    static let iconTitleSpacing: CGFloat = 5
    static let badgeFontSize: CGFloat = 12
    static let badgeFillAlpha: CGFloat = 0.25
    static let badgeHeight: CGFloat = 16
    static let badgePadding: CGFloat = 5
    static let highlightBorder: CGFloat = 2
    static let highlightAlpha: CGFloat = 0.2
    static let readableWidthMillimeters: CGFloat = 600
    static let usableScreenWidthShare: ClosedRange<CGFloat> = 0.45...0.9
    static let minUsableWidthShare: CGFloat = 0.6
    static let maxUsableWidthShare: CGFloat = 0.9
    static let maxScreenHeightShare: CGFloat = 0.8
}

enum Setting: String, CaseIterable {
    case showAllSpaces, showMinimizedWindows, showWindowlessApps

    var title: String {
        switch self {
        case .showAllSpaces: "Show Windows from All Spaces"
        case .showMinimizedWindows: "Show Minimized Windows"
        case .showWindowlessApps: "Show Apps Without Windows"
        }
    }

    var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: rawValue) }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: rawValue) }
    }
}
