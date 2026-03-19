import AppKit
import Terminal
import Config

public protocol SplitContainerDelegate: AnyObject {
    func splitContainer(_ container: SplitContainer, didClickLeaf leafID: UUID)
    func splitContainer(_ container: SplitContainer, didResizeSplit firstID: UUID, secondID: UUID, ratio: CGFloat)
}

public final class SplitContainer: NSView, SplitDividerDelegate {
    public weak var splitDelegate: SplitContainerDelegate?

    private var splitRoot: SplitNode = .leaf(id: UUID())
    private var activeLeaf: UUID = UUID()
    private var terminalViews: [UUID: TerminalNSView] = [:]
    private var dividers: [SplitDivider] = []

    public var viewFactory: ((UUID) -> TerminalNSView)?

    override public var isFlipped: Bool { true }

    public func update(splitRoot: SplitNode, activeLeaf: UUID) {
        self.splitRoot = splitRoot
        self.activeLeaf = activeLeaf
        rebuildViews()
        needsLayout = true
    }

    private func rebuildViews() {
        let currentIDs = Set(splitRoot.leafIDs)
        let existingIDs = Set(terminalViews.keys)

        for id in existingIDs.subtracting(currentIDs) {
            terminalViews[id]?.removeFromSuperview()
            terminalViews.removeValue(forKey: id)
        }

        for id in currentIDs.subtracting(existingIDs) {
            if let view = viewFactory?(id) {
                terminalViews[id] = view
                addSubview(view)
            }
        }

        for d in dividers { d.removeFromSuperview() }
        dividers.removeAll()

        addDividers(for: splitRoot)
    }

    private func addDividers(for node: SplitNode) {
        guard case .split(let axis, _, let first, let second) = node else { return }
        let divider = SplitDivider(axis: axis)
        divider.delegate = self
        addSubview(divider)
        dividers.append(divider)

        addDividers(for: first)
        addDividers(for: second)
    }

    override public func layout() {
        super.layout()
        var dividerIdx = 0
        layoutNode(splitRoot, in: bounds, dividerIdx: &dividerIdx)

        for (id, view) in terminalViews {
            view.layer?.borderWidth = id == activeLeaf ? 1 : 0
            view.layer?.borderColor = id == activeLeaf
                ? NSColor(srgbRed: 0.3, green: 0.3, blue: 0.8, alpha: 0.5).cgColor
                : nil
        }
    }

    private func layoutNode(_ node: SplitNode, in rect: CGRect, dividerIdx: inout Int) {
        switch node {
        case .leaf(let id):
            terminalViews[id]?.frame = rect
            terminalViews[id]?.resize(withOldSuperviewSize: rect.size)

        case .split(let axis, let ratio, let first, let second):
            let dividerSize = SplitDivider.hitThickness
            let available: CGFloat
            let firstRect: CGRect
            let secondRect: CGRect
            let dividerRect: CGRect

            switch axis {
            case .horizontal:
                available = rect.width - dividerSize
                let firstWidth = available * ratio
                firstRect = CGRect(x: rect.minX, y: rect.minY, width: firstWidth, height: rect.height)
                dividerRect = CGRect(x: rect.minX + firstWidth, y: rect.minY, width: dividerSize, height: rect.height)
                secondRect = CGRect(x: rect.minX + firstWidth + dividerSize, y: rect.minY, width: available - firstWidth, height: rect.height)
            case .vertical:
                available = rect.height - dividerSize
                let firstHeight = available * ratio
                firstRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: firstHeight)
                dividerRect = CGRect(x: rect.minX, y: rect.minY + firstHeight, width: rect.width, height: dividerSize)
                secondRect = CGRect(x: rect.minX, y: rect.minY + firstHeight + dividerSize, width: rect.width, height: available - firstHeight)
            }

            if dividerIdx < dividers.count {
                dividers[dividerIdx].frame = dividerRect
                dividerIdx += 1
            }

            layoutNode(first, in: firstRect, dividerIdx: &dividerIdx)
            layoutNode(second, in: secondRect, dividerIdx: &dividerIdx)
        }
    }

    override public func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        for (id, view) in terminalViews {
            if view.frame.contains(loc) {
                splitDelegate?.splitContainer(self, didClickLeaf: id)
                window?.makeFirstResponder(view)
                return
            }
        }
    }

    public func splitDivider(_ divider: SplitDivider, didDragTo position: CGFloat) {
        guard let dividerIndex = dividers.firstIndex(of: divider) else { return }

        let containerRect = bounds
        var idx = 0
        if let (firstID, secondID, axis) = findSplitForDivider(splitRoot, in: containerRect, targetIdx: dividerIndex, currentIdx: &idx) {
            let ratio: CGFloat
            switch axis {
            case .horizontal:
                ratio = (position - containerRect.minX) / (containerRect.width - SplitDivider.hitThickness)
            case .vertical:
                ratio = (position - containerRect.minY) / (containerRect.height - SplitDivider.hitThickness)
            }
            splitDelegate?.splitContainer(self, didResizeSplit: firstID, secondID: secondID, ratio: ratio)
        }
    }

    private func findSplitForDivider(_ node: SplitNode, in rect: CGRect, targetIdx: Int, currentIdx: inout Int) -> (UUID, UUID, SplitAxis)? {
        guard case .split(let axis, _, let first, let second) = node else { return nil }

        if currentIdx == targetIdx {
            let firstIDs = first.leafIDs
            let secondIDs = second.leafIDs
            guard let fID = firstIDs.first, let sID = secondIDs.first else { return nil }
            return (fID, sID, axis)
        }
        currentIdx += 1

        if let result = findSplitForDivider(first, in: rect, targetIdx: targetIdx, currentIdx: &currentIdx) {
            return result
        }
        return findSplitForDivider(second, in: rect, targetIdx: targetIdx, currentIdx: &currentIdx)
    }

    public func terminalView(for leafID: UUID) -> TerminalNSView? {
        return terminalViews[leafID]
    }
}
