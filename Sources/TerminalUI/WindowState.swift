import Foundation
import Terminal

public struct Tab {
    public let id: UUID
    public var title: String
    public var splitRoot: SplitNode
    public var activeLeaf: UUID
    public var sessions: [UUID: TerminalSession]

    public init(columns: Int, rows: Int) {
        let leafID = UUID()
        self.id = UUID()
        self.title = "zsh"
        self.splitRoot = .leaf(id: leafID)
        self.activeLeaf = leafID
        let session = TerminalSession(columns: columns, rows: rows)
        self.sessions = [leafID: session]
    }
}

public final class WindowState {
    public var tabs: [Tab] = []
    public var activeTabIndex: Int = 0

    public var activeTab: Tab? {
        guard activeTabIndex >= 0, activeTabIndex < tabs.count else { return nil }
        return tabs[activeTabIndex]
    }

    private let defaultColumns: Int
    private let defaultRows: Int

    public init(columns: Int, rows: Int) {
        self.defaultColumns = columns
        self.defaultRows = rows
    }

    public func createInitialTab() -> Tab {
        let tab = Tab(columns: defaultColumns, rows: defaultRows)
        tabs.append(tab)
        activeTabIndex = 0
        return tab
    }

    @discardableResult
    public func newTab() -> Tab {
        let tab = Tab(columns: defaultColumns, rows: defaultRows)
        tabs.insert(tab, at: activeTabIndex + 1)
        activeTabIndex += 1
        return tab
    }

    public func closeTab(at index: Int) -> [UUID]? {
        guard index >= 0, index < tabs.count else { return [] }

        let closedSessions = Array(tabs[index].sessions.keys)

        if tabs.count == 1 {
            return nil
        }

        tabs.remove(at: index)
        if activeTabIndex >= tabs.count {
            activeTabIndex = tabs.count - 1
        } else if activeTabIndex > index {
            activeTabIndex -= 1
        }
        return closedSessions
    }

    public func selectTab(at index: Int) {
        guard index >= 0, index < tabs.count else { return }
        activeTabIndex = index
    }

    public func selectNextTab() {
        activeTabIndex = (activeTabIndex + 1) % tabs.count
    }

    public func selectPreviousTab() {
        activeTabIndex = (activeTabIndex - 1 + tabs.count) % tabs.count
    }

    @discardableResult
    public func splitActiveLeaf(axis: SplitAxis) -> TerminalSession? {
        guard var tab = activeTab else { return nil }
        let newID = tab.splitRoot.split(leafID: tab.activeLeaf, axis: axis)
        guard let id = newID else { return nil }

        let session = TerminalSession(columns: defaultColumns, rows: defaultRows)
        tab.sessions[id] = session
        tab.activeLeaf = id
        tabs[activeTabIndex] = tab
        return session
    }

    public func closeActiveLeaf() -> UUID? {
        guard var tab = activeTab else { return nil }
        let closingID = tab.activeLeaf

        guard tab.splitRoot.leafIDs.count > 1 else { return nil }

        let nextID = tab.splitRoot.nextLeaf(after: closingID) ?? closingID
        tab.splitRoot.close(leafID: closingID)
        tab.sessions.removeValue(forKey: closingID)
        tab.activeLeaf = nextID
        tabs[activeTabIndex] = tab
        return closingID
    }

    public func focusNextSplit() {
        guard var tab = activeTab else { return }
        if let next = tab.splitRoot.nextLeaf(after: tab.activeLeaf) {
            tab.activeLeaf = next
            tabs[activeTabIndex] = tab
        }
    }

    public func focusPreviousSplit() {
        guard var tab = activeTab else { return }
        if let prev = tab.splitRoot.previousLeaf(before: tab.activeLeaf) {
            tab.activeLeaf = prev
            tabs[activeTabIndex] = tab
        }
    }

    public func updateActiveTabTitle(_ title: String) {
        guard activeTabIndex < tabs.count else { return }
        tabs[activeTabIndex].title = title
    }
}
