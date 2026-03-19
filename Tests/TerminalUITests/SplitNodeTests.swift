import Testing
import Foundation
@testable import TerminalUI

struct SplitNodeTests {
    @Test func singleLeaf() {
        let id = UUID()
        let node = SplitNode.leaf(id: id)
        #expect(node.isLeaf)
        #expect(node.leafIDs == [id])
    }

    @Test func splitHorizontal() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)
        #expect(id2 != nil)
        #expect(node.leafIDs.count == 2)
        #expect(node.leafIDs.contains(id1))
        #expect(node.leafIDs.contains(id2!))
    }

    @Test func splitVertical() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .vertical)
        #expect(id2 != nil)
        #expect(node.leafIDs.count == 2)
    }

    @Test func splitNonexistentLeaf() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let result = node.split(leafID: UUID(), axis: .horizontal)
        #expect(result == nil)
    }

    @Test func closeLeafInSplit() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        let closed = node.close(leafID: id2)
        #expect(closed == true)
        #expect(node.isLeaf)
        #expect(node.leafIDs == [id1])
    }

    @Test func closeOnlyLeafReturnsFalse() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let closed = node.close(leafID: id1)
        #expect(closed == false)
    }

    @Test func nextLeaf() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        let next = node.nextLeaf(after: id1)
        #expect(next == id2)
        let nextWrap = node.nextLeaf(after: id2)
        #expect(nextWrap == id1)
    }

    @Test func previousLeaf() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        let prev = node.previousLeaf(before: id2)
        #expect(prev == id1)
        let prevWrap = node.previousLeaf(before: id1)
        #expect(prevWrap == id2)
    }

    @Test func ratioDefault() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        _ = node.split(leafID: id1, axis: .horizontal)
        if case .split(_, let ratio, _, _) = node {
            #expect(abs(ratio - 0.5) < 0.001)
        } else {
            #expect(Bool(false), "Expected split node")
        }
    }

    @Test func updateRatio() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        node.updateRatio(first: id1, second: id2, ratio: 0.7)
        if case .split(_, let ratio, _, _) = node {
            #expect(abs(ratio - 0.7) < 0.001)
        }
    }

    @Test func ratioClampedMin() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        node.updateRatio(first: id1, second: id2, ratio: 0.01)
        if case .split(_, let ratio, _, _) = node {
            #expect(ratio >= 0.1)
        }
    }

    @Test func ratioClampedMax() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        node.updateRatio(first: id1, second: id2, ratio: 0.99)
        if case .split(_, let ratio, _, _) = node {
            #expect(ratio <= 0.9)
        }
    }

    @Test func nestedSplit() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        let id3 = node.split(leafID: id2, axis: .vertical)!
        #expect(node.leafIDs.count == 3)
        #expect(node.leafIDs.contains(id1))
        #expect(node.leafIDs.contains(id2))
        #expect(node.leafIDs.contains(id3))
    }

    @Test func closeInNestedSplit() {
        let id1 = UUID()
        var node = SplitNode.leaf(id: id1)
        let id2 = node.split(leafID: id1, axis: .horizontal)!
        let id3 = node.split(leafID: id2, axis: .vertical)!
        let closed = node.close(leafID: id3)
        #expect(closed == true)
        #expect(node.leafIDs.count == 2)
        #expect(node.leafIDs.contains(id1))
        #expect(node.leafIDs.contains(id2))
    }
}
