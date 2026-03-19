import AppKit

public protocol SplitDividerDelegate: AnyObject {
    func splitDivider(_ divider: SplitDivider, didDragTo position: CGFloat)
}

public final class SplitDivider: NSView {
    public weak var delegate: SplitDividerDelegate?
    public let axis: SplitAxis
    private var isDragging = false

    public static let visualThickness: CGFloat = 1
    public static let hitThickness: CGFloat = 4

    override public var isFlipped: Bool { true }

    public init(axis: SplitAxis) {
        self.axis = axis
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override public func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let color = isDragging
            ? NSColor(srgbRed: 0.4, green: 0.4, blue: 0.9, alpha: 1)
            : NSColor(srgbRed: 0.25, green: 0.25, blue: 0.25, alpha: 1)
        color.setFill()

        switch axis {
        case .horizontal:
            let x = (bounds.width - Self.visualThickness) / 2
            ctx.fill(CGRect(x: x, y: 0, width: Self.visualThickness, height: bounds.height))
        case .vertical:
            let y = (bounds.height - Self.visualThickness) / 2
            ctx.fill(CGRect(x: 0, y: y, width: bounds.width, height: Self.visualThickness))
        }
    }

    override public func resetCursorRects() {
        let cursor: NSCursor = axis == .horizontal ? .resizeLeftRight : .resizeUpDown
        addCursorRect(bounds, cursor: cursor)
    }

    override public func mouseDown(with event: NSEvent) {
        isDragging = true
        needsDisplay = true
    }

    override public func mouseDragged(with event: NSEvent) {
        guard let superview = superview else { return }
        let loc = superview.convert(event.locationInWindow, from: nil)
        let position: CGFloat
        switch axis {
        case .horizontal:
            position = loc.x
        case .vertical:
            position = loc.y
        }
        delegate?.splitDivider(self, didDragTo: position)
    }

    override public func mouseUp(with event: NSEvent) {
        isDragging = false
        needsDisplay = true
    }
}
