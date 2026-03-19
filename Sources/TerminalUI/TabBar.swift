import AppKit

public protocol TabBarDelegate: AnyObject {
    func tabBar(_ tabBar: TabBar, didSelectTabAt index: Int)
    func tabBar(_ tabBar: TabBar, didCloseTabAt index: Int)
    func tabBarDidRequestNewTab(_ tabBar: TabBar)
}

public final class TabBar: NSView {
    public weak var delegate: TabBarDelegate?

    private var tabTitles: [String] = []
    private var activeIndex: Int = 0
    private var myTrackingAreas: [NSTrackingArea] = []
    private var hoveredTab: Int? = nil

    public static let barHeight: CGFloat = 28

    override public var isFlipped: Bool { true }

    public func update(titles: [String], activeIndex: Int) {
        self.tabTitles = titles
        self.activeIndex = activeIndex
        needsDisplay = true
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let barBG = NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1)
        barBG.setFill()
        ctx.fill(bounds)

        NSColor(srgbRed: 0.2, green: 0.2, blue: 0.2, alpha: 1).setFill()
        ctx.fill(CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1))

        let tabWidth: CGFloat = min(180, max(80, (bounds.width - 30) / CGFloat(max(tabTitles.count, 1))))
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)

        for (i, title) in tabTitles.enumerated() {
            let x = CGFloat(i) * tabWidth
            let tabRect = CGRect(x: x, y: 0, width: tabWidth, height: bounds.height - 1)

            if i == activeIndex {
                NSColor(srgbRed: 0.18, green: 0.18, blue: 0.18, alpha: 1).setFill()
                ctx.fill(tabRect)
                NSColor(srgbRed: 0.4, green: 0.4, blue: 0.9, alpha: 1).setFill()
                ctx.fill(CGRect(x: x, y: bounds.height - 2, width: tabWidth, height: 2))
            } else if hoveredTab == i {
                NSColor(srgbRed: 0.15, green: 0.15, blue: 0.15, alpha: 1).setFill()
                ctx.fill(tabRect)
            }

            if i > 0 {
                NSColor(srgbRed: 0.25, green: 0.25, blue: 0.25, alpha: 0.5).setFill()
                ctx.fill(CGRect(x: x, y: 4, width: 1, height: bounds.height - 8))
            }

            let textColor = i == activeIndex
                ? NSColor(srgbRed: 0.9, green: 0.9, blue: 0.9, alpha: 1)
                : NSColor(srgbRed: 0.6, green: 0.6, blue: 0.6, alpha: 1)

            let maxTextWidth = tabWidth - 24
            let truncated = truncateTitle(title, font: font, maxWidth: maxTextWidth)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
            ]
            let attrStr = NSAttributedString(string: truncated, attributes: attrs)
            let size = attrStr.size()
            let textY = (bounds.height - 1 - size.height) / 2
            attrStr.draw(at: CGPoint(x: x + 8, y: textY))

            if i == activeIndex || hoveredTab == i {
                let closeAttrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 10, weight: .regular),
                    .foregroundColor: NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1),
                ]
                let closeStr = NSAttributedString(string: "\u{00D7}", attributes: closeAttrs)
                let closeSize = closeStr.size()
                let closeX = x + tabWidth - closeSize.width - 6
                let closeY = (bounds.height - 1 - closeSize.height) / 2
                closeStr.draw(at: CGPoint(x: closeX, y: closeY))
            }
        }

        let plusX = CGFloat(tabTitles.count) * tabWidth + 4
        let plusAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .light),
            .foregroundColor: NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1),
        ]
        let plusStr = NSAttributedString(string: "+", attributes: plusAttrs)
        let plusSize = plusStr.size()
        let plusY = (bounds.height - 1 - plusSize.height) / 2
        plusStr.draw(at: CGPoint(x: plusX, y: plusY))
    }

    private func truncateTitle(_ title: String, font: NSFont, maxWidth: CGFloat) -> String {
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let full = NSAttributedString(string: title, attributes: attrs)
        if full.size().width <= maxWidth { return title }
        var t = title
        while !t.isEmpty {
            t = String(t.dropLast())
            let test = NSAttributedString(string: t + "\u{2026}", attributes: attrs)
            if test.size().width <= maxWidth { return t + "\u{2026}" }
        }
        return "\u{2026}"
    }

    override public func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let tabWidth = min(180, max(80, (bounds.width - 30) / CGFloat(max(tabTitles.count, 1))))
        let clickedIdx = Int(loc.x / tabWidth)

        let plusX = CGFloat(tabTitles.count) * tabWidth
        if loc.x >= plusX && loc.x < plusX + 24 {
            delegate?.tabBarDidRequestNewTab(self)
            return
        }

        guard clickedIdx >= 0, clickedIdx < tabTitles.count else { return }

        let closeX = CGFloat(clickedIdx + 1) * tabWidth - 16
        if loc.x >= closeX {
            delegate?.tabBar(self, didCloseTabAt: clickedIdx)
            return
        }

        delegate?.tabBar(self, didSelectTabAt: clickedIdx)
    }

    override public func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in myTrackingAreas { removeTrackingArea(area) }
        myTrackingAreas.removeAll()
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        myTrackingAreas.append(area)
    }

    override public func mouseMoved(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let tabWidth = min(180, max(80, (bounds.width - 30) / CGFloat(max(tabTitles.count, 1))))
        let idx = Int(loc.x / tabWidth)
        let newHovered = (idx >= 0 && idx < tabTitles.count) ? idx : nil
        if newHovered != hoveredTab {
            hoveredTab = newHovered
            needsDisplay = true
        }
    }

    override public func mouseExited(with event: NSEvent) {
        hoveredTab = nil
        needsDisplay = true
    }
}
