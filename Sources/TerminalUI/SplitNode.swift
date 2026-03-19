import Foundation

public enum SplitAxis: Sendable {
    case horizontal  // side by side (left | right)
    case vertical    // stacked (top / bottom)
}

public indirect enum SplitNode {
    case leaf(id: UUID)
    case split(axis: SplitAxis, ratio: CGFloat, first: SplitNode, second: SplitNode)

    public var isLeaf: Bool {
        if case .leaf = self { return true }
        return false
    }

    public var leafIDs: [UUID] {
        switch self {
        case .leaf(let id):
            return [id]
        case .split(_, _, let first, let second):
            return first.leafIDs + second.leafIDs
        }
    }

    @discardableResult
    public mutating func split(leafID: UUID, axis: SplitAxis) -> UUID? {
        switch self {
        case .leaf(let id) where id == leafID:
            let newID = UUID()
            self = .split(
                axis: axis,
                ratio: 0.5,
                first: .leaf(id: id),
                second: .leaf(id: newID)
            )
            return newID
        case .leaf:
            return nil
        case .split(let ax, let ratio, var first, var second):
            if let result = first.split(leafID: leafID, axis: axis) {
                self = .split(axis: ax, ratio: ratio, first: first, second: second)
                return result
            }
            if let result = second.split(leafID: leafID, axis: axis) {
                self = .split(axis: ax, ratio: ratio, first: first, second: second)
                return result
            }
            return nil
        }
    }

    @discardableResult
    public mutating func close(leafID: UUID) -> Bool {
        if case .leaf = self { return false }

        guard case .split(let axis, let ratio, var first, var second) = self else { return false }

        if case .leaf(let id) = first, id == leafID {
            self = second
            return true
        }
        if case .leaf(let id) = second, id == leafID {
            self = first
            return true
        }

        if first.close(leafID: leafID) {
            self = .split(axis: axis, ratio: ratio, first: first, second: second)
            return true
        }
        if second.close(leafID: leafID) {
            self = .split(axis: axis, ratio: ratio, first: first, second: second)
            return true
        }

        return false
    }

    public func nextLeaf(after id: UUID) -> UUID? {
        let ids = leafIDs
        guard let idx = ids.firstIndex(of: id) else { return nil }
        let nextIdx = (idx + 1) % ids.count
        return ids[nextIdx]
    }

    public func previousLeaf(before id: UUID) -> UUID? {
        let ids = leafIDs
        guard let idx = ids.firstIndex(of: id) else { return nil }
        let prevIdx = (idx - 1 + ids.count) % ids.count
        return ids[prevIdx]
    }

    public mutating func updateRatio(first firstID: UUID, second secondID: UUID, ratio: CGFloat) {
        let clamped = min(0.9, max(0.1, ratio))
        guard case .split(let axis, let currentRatio, var first, var second) = self else { return }

        let firstContains = first.leafIDs.contains(firstID)
        let secondContains = second.leafIDs.contains(secondID)
        if firstContains && secondContains {
            self = .split(axis: axis, ratio: clamped, first: first, second: second)
            return
        }

        first.updateRatio(first: firstID, second: secondID, ratio: ratio)
        second.updateRatio(first: firstID, second: secondID, ratio: ratio)
        self = .split(axis: axis, ratio: currentRatio, first: first, second: second)
    }
}
