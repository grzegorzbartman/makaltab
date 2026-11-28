import AppKit

/// Every tunable value in one place. These mirror AltTab's "Titles" style at size "Small";
/// there is deliberately no settings UI.
enum Config {
    static let showDelay: TimeInterval = 0.1      // quick ⌘⇥ switches without flashing the panel
    static let iconSize: CGFloat = 18
    static let fontSize: CGFloat = 13
    static let rowInset: CGFloat = 7              // padding inside a row
    static let panelPadding: CGFloat = 18
    static let panelCornerRadius: CGFloat = 23
    static let rowCornerRadius: CGFloat = 10
    static let iconTitleSpacing: CGFloat = 5
    static let highlightBorder: CGFloat = 2
    static let highlightAlpha: CGFloat = 0.2
    static let minWidthRatio: CGFloat = 0.6       // of the usable screen width
    static let maxWidthRatio: CGFloat = 0.9
    static let maxHeightRatio: CGFloat = 0.8      // of the screen height
}
