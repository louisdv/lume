import AppKit
import Terminal
import TerminalUI
import Config

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var windowState: WindowState!
    var settings: Settings!
    var theme: Theme!

    // UI components
    var tabBar: TabBar!
    var splitContainer: SplitContainer!
    var searchBar: SearchBar?

    // Search state
    var searchMatches: [SearchMatch] = []
    var currentMatchIndex: Int = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = Settings.load()
        theme = settings.resolveTheme()

        let cols = 100
        let rows = 30
        windowState = WindowState(columns: cols, rows: rows)

        let contentView = NSView()
        contentView.wantsLayer = true

        tabBar = TabBar()
        tabBar.delegate = self
        contentView.addSubview(tabBar)

        splitContainer = SplitContainer()
        splitContainer.splitDelegate = self
        splitContainer.viewFactory = { [weak self] leafID in
            self?.makeTerminalView(for: leafID) ?? TerminalNSView()
        }
        contentView.addSubview(splitContainer)

        let sampleView = TerminalNSView(font: resolveFont())
        let cellWidth = sampleView.cellWidth
        let cellHeight = sampleView.cellHeight
        let windowWidth = CGFloat(cols) * cellWidth
        let windowHeight = CGFloat(rows) * cellHeight + TabBar.barHeight

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Lume"
        window.contentView = contentView
        window.center()
        window.minSize = NSSize(width: 80 * cellWidth, height: 24 * cellHeight + TabBar.barHeight)
        window.delegate = self

        if settings.windowOpacity < 1.0 {
            window.isOpaque = false
            window.backgroundColor = .clear
            window.alphaValue = CGFloat(settings.windowOpacity)
        }

        self.window = window

        let tab = windowState.createInitialTab()
        startSession(for: tab.activeLeaf, in: tab)
        refreshUI()

        // Intercept Cmd+ keyboard shortcuts
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.modifierFlags.contains(.command) || (event.modifierFlags.contains(.control) && event.keyCode == 48) {
                let chars = event.charactersIgnoringModifiers ?? ""
                // Don't intercept Cmd+C/V — let TerminalNSView handle those
                if chars == "c" || chars == "v" { return event }
                if self.handleKeyboardShortcut(event) {
                    return nil // consumed
                }
            }
            return event
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        focusActiveTerminal()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func resolveFont() -> NSFont {
        if let font = NSFont(name: settings.fontFamily, size: CGFloat(settings.fontSize)) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: CGFloat(settings.fontSize), weight: .regular)
    }

    private func makeTerminalView(for leafID: UUID) -> TerminalNSView {
        let view = TerminalNSView(font: resolveFont())
        view.theme = theme
        view.cursorStyle = settings.cursorStyle
        view.cursorBlink = settings.cursorBlink
        view.wantsLayer = true

        if let tab = windowState.activeTab,
           let session = tab.sessions[leafID] {
            view.session = session
        }
        return view
    }

    private func startSession(for leafID: UUID, in tab: Tab) {
        guard let session = tab.sessions[leafID] else { return }
        session.delegate = self
        do {
            try session.start()
        } catch {
            NSLog("[Lume] Failed to start session: %@", "\(error)")
        }
    }

    private func refreshUI() {
        guard let contentView = window?.contentView else { return }
        let bounds = contentView.bounds

        let showTabBar = windowState.tabs.count > 1
        let tabBarHeight: CGFloat = showTabBar ? TabBar.barHeight : 0
        tabBar.isHidden = !showTabBar
        tabBar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: tabBarHeight)
        tabBar.update(
            titles: windowState.tabs.map { $0.title },
            activeIndex: windowState.activeTabIndex
        )

        let splitY = tabBarHeight
        let splitHeight = bounds.height - tabBarHeight
        splitContainer.frame = CGRect(x: 0, y: splitY, width: bounds.width, height: splitHeight)

        if let tab = windowState.activeTab {
            splitContainer.update(splitRoot: tab.splitRoot, activeLeaf: tab.activeLeaf)

            for (leafID, session) in tab.sessions {
                if let view = splitContainer.terminalView(for: leafID) {
                    view.session = session
                    view.theme = theme
                }
            }
        }

        window?.title = windowState.activeTab?.title ?? "Lume"
    }

    private func focusActiveTerminal() {
        guard let tab = windowState.activeTab,
              let view = splitContainer.terminalView(for: tab.activeLeaf) else { return }
        window?.makeFirstResponder(view)
    }

    private func openSearch() {
        guard searchBar == nil, let contentView = window?.contentView else { return }
        let bar = SearchBar()
        bar.searchDelegate = self
        let width = contentView.bounds.width
        bar.frame = CGRect(x: 0, y: tabBar.isHidden ? 0 : TabBar.barHeight, width: width, height: SearchBar.barHeight)
        contentView.addSubview(bar)
        searchBar = bar
        bar.activate()
    }

    private func closeSearch() {
        searchBar?.removeFromSuperview()
        searchBar = nil
        searchMatches = []
        currentMatchIndex = 0
        if let tab = windowState.activeTab,
           let view = splitContainer.terminalView(for: tab.activeLeaf) {
            view.searchMatches = []
            view.currentMatchIndex = -1
        }
        focusActiveTerminal()
    }

    private func performSearch(query: String, isRegex: Bool) {
        guard let tab = windowState.activeTab,
              let session = tab.sessions[tab.activeLeaf] else { return }

        let state = session.state
        var lines: [String] = []

        let sbCount = state.scrollbackCount
        for i in 0..<sbCount {
            lines.append(state.textForScrollbackRow(i))
        }
        for r in 0..<state.rows {
            lines.append(state.textForRow(r))
        }

        searchMatches = TerminalSearch.search(query: query, in: lines, useRegex: isRegex)
        currentMatchIndex = searchMatches.isEmpty ? -1 : 0

        searchBar?.updateCount(current: searchMatches.isEmpty ? 0 : 1, total: searchMatches.count)
        searchBar?.setInvalidRegex(isRegex && searchMatches.isEmpty && !query.isEmpty)

        updateSearchHighlights()
    }

    private func updateSearchHighlights() {
        guard let tab = windowState.activeTab,
              let view = splitContainer.terminalView(for: tab.activeLeaf) else { return }
        view.searchMatches = searchMatches
        view.currentMatchIndex = currentMatchIndex
    }
}

// MARK: - NSWindowDelegate

extension AppDelegate: NSWindowDelegate {
    func windowDidResize(_ notification: Notification) {
        refreshUI()
        guard let tab = windowState.activeTab else { return }
        for (leafID, session) in tab.sessions {
            if let view = splitContainer.terminalView(for: leafID) {
                let cols = max(Int(view.bounds.width / view.cellWidth), 1)
                let rows = max(Int(view.bounds.height / view.cellHeight), 1)
                session.resize(columns: cols, rows: rows)
            }
        }
    }
}

// MARK: - TerminalSessionDelegate

extension AppDelegate: TerminalSessionDelegate {
    func terminalSessionDidUpdateState(_ session: TerminalSession) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let tab = self.windowState.activeTab else { return }
            for (leafID, s) in tab.sessions {
                if s === session {
                    self.splitContainer.terminalView(for: leafID)?.refresh()
                    break
                }
            }
        }
    }

    func terminalSessionDidClose(_ session: TerminalSession) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for (tabIdx, var tab) in self.windowState.tabs.enumerated() {
                for (leafID, s) in tab.sessions {
                    if s === session {
                        if tab.splitRoot.leafIDs.count == 1 {
                            if let _ = self.windowState.closeTab(at: tabIdx) {
                            } else {
                                NSApp.terminate(nil)
                                return
                            }
                        } else {
                            if tab.activeLeaf == leafID {
                                tab.activeLeaf = tab.splitRoot.nextLeaf(after: leafID) ?? tab.activeLeaf
                            }
                            tab.splitRoot.close(leafID: leafID)
                            tab.sessions.removeValue(forKey: leafID)
                            self.windowState.tabs[tabIdx] = tab
                        }
                        self.refreshUI()
                        self.focusActiveTerminal()
                        return
                    }
                }
            }
        }
    }

    func terminalSessionDidUpdateTitle(_ session: TerminalSession, title: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let tab = self.windowState.activeTab else { return }
            if tab.sessions[tab.activeLeaf] === session {
                self.windowState.updateActiveTabTitle(title)
                self.window?.title = title
                self.tabBar.update(
                    titles: self.windowState.tabs.map { $0.title },
                    activeIndex: self.windowState.activeTabIndex
                )
            }
        }
    }
}

// MARK: - TabBarDelegate

extension AppDelegate: TabBarDelegate {
    func tabBar(_ tabBar: TabBar, didSelectTabAt index: Int) {
        windowState.selectTab(at: index)
        closeSearch()
        refreshUI()
        focusActiveTerminal()
    }

    func tabBar(_ tabBar: TabBar, didCloseTabAt index: Int) {
        if let result = windowState.closeTab(at: index) {
            for _ in result { }
            refreshUI()
            focusActiveTerminal()
        } else {
            NSApp.terminate(nil)
        }
    }

    func tabBarDidRequestNewTab(_ tabBar: TabBar) {
        let tab = windowState.newTab()
        startSession(for: tab.activeLeaf, in: tab)
        refreshUI()
        focusActiveTerminal()
    }
}

// MARK: - SplitContainerDelegate

extension AppDelegate: SplitContainerDelegate {
    func splitContainer(_ container: SplitContainer, didClickLeaf leafID: UUID) {
        guard var tab = windowState.activeTab else { return }
        tab.activeLeaf = leafID
        windowState.tabs[windowState.activeTabIndex] = tab
        closeSearch()
        refreshUI()
        focusActiveTerminal()
    }

    func splitContainer(_ container: SplitContainer, didResizeSplit firstID: UUID, secondID: UUID, ratio: CGFloat) {
        guard var tab = windowState.activeTab else { return }
        tab.splitRoot.updateRatio(first: firstID, second: secondID, ratio: ratio)
        windowState.tabs[windowState.activeTabIndex] = tab
        refreshUI()
    }
}

// MARK: - SearchBarDelegate

extension AppDelegate: SearchBarDelegate {
    func searchBar(_ searchBar: SearchBar, didUpdateQuery query: String, isRegex: Bool) {
        performSearch(query: query, isRegex: isRegex)
    }

    func searchBarDidRequestNextMatch(_ searchBar: SearchBar) {
        guard !searchMatches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex + 1) % searchMatches.count
        searchBar.updateCount(current: currentMatchIndex + 1, total: searchMatches.count)
        updateSearchHighlights()
        scrollToCurrentMatch()
    }

    func searchBarDidRequestPreviousMatch(_ searchBar: SearchBar) {
        guard !searchMatches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex - 1 + searchMatches.count) % searchMatches.count
        searchBar.updateCount(current: currentMatchIndex + 1, total: searchMatches.count)
        updateSearchHighlights()
        scrollToCurrentMatch()
    }

    func searchBarDidRequestClose(_ searchBar: SearchBar) {
        closeSearch()
    }

    private func scrollToCurrentMatch() {
        guard currentMatchIndex >= 0, currentMatchIndex < searchMatches.count,
              let tab = windowState.activeTab,
              let view = splitContainer.terminalView(for: tab.activeLeaf),
              let session = tab.sessions[tab.activeLeaf] else { return }

        let match = searchMatches[currentMatchIndex]
        let sbCount = session.state.scrollbackCount
        if match.line < sbCount {
            view.scrollOffset = sbCount - match.line
        } else {
            view.scrollOffset = 0
        }
        view.refresh()
    }
}

// MARK: - Keyboard shortcuts

extension AppDelegate {
    @objc func handleKeyboardShortcut(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let hasCmd = mods.contains(.command)
        let hasShift = mods.contains(.shift)
        let hasCtrl = mods.contains(.control)
        let chars = event.charactersIgnoringModifiers ?? ""
        let keyCode = event.keyCode

        if hasCtrl && keyCode == 48 {
            if hasShift {
                windowState.selectPreviousTab()
            } else {
                windowState.selectNextTab()
            }
            closeSearch()
            refreshUI()
            focusActiveTerminal()
            return true
        }

        guard hasCmd else { return false }

        switch chars {
        case "t":
            tabBarDidRequestNewTab(tabBar)
            return true
        case "w":
            handleClose()
            return true
        case "d":
            if hasShift {
                if let _ = windowState.splitActiveLeaf(axis: .vertical) {
                    startSession(for: windowState.activeTab!.activeLeaf, in: windowState.activeTab!)
                    refreshUI()
                    focusActiveTerminal()
                }
            } else {
                if let _ = windowState.splitActiveLeaf(axis: .horizontal) {
                    startSession(for: windowState.activeTab!.activeLeaf, in: windowState.activeTab!)
                    refreshUI()
                    focusActiveTerminal()
                }
            }
            return true
        case "[":
            windowState.focusPreviousSplit()
            closeSearch()
            refreshUI()
            focusActiveTerminal()
            return true
        case "]":
            windowState.focusNextSplit()
            closeSearch()
            refreshUI()
            focusActiveTerminal()
            return true
        case "{":
            windowState.selectPreviousTab()
            closeSearch()
            refreshUI()
            focusActiveTerminal()
            return true
        case "}":
            windowState.selectNextTab()
            closeSearch()
            refreshUI()
            focusActiveTerminal()
            return true
        case "f":
            if searchBar != nil {
                closeSearch()
            } else {
                openSearch()
            }
            return true
        case "1", "2", "3", "4", "5", "6", "7", "8", "9":
            if let num = Int(chars) {
                windowState.selectTab(at: num - 1)
                closeSearch()
                refreshUI()
                focusActiveTerminal()
                return true
            }
            return false
        default:
            return false
        }
    }

    private func handleClose() {
        guard let tab = windowState.activeTab else { return }
        if tab.splitRoot.leafIDs.count > 1 {
            if let _ = windowState.closeActiveLeaf() { }
            refreshUI()
            focusActiveTerminal()
        } else {
            tabBar(tabBar, didCloseTabAt: windowState.activeTabIndex)
        }
    }
}

// MARK: - Entry point

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
