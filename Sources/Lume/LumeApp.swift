import AppKit
import Terminal
import TerminalUI

class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var session: TerminalSession!
    var terminalView: TerminalNSView!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let view = TerminalNSView()
        self.terminalView = view

        let cols = 100
        let rows = 30
        let session = TerminalSession(columns: cols, rows: rows)
        self.session = session
        view.session = session
        session.delegate = self

        let cellWidth = view.cellWidth
        let cellHeight = view.cellHeight
        let windowWidth = CGFloat(cols) * cellWidth
        let windowHeight = CGFloat(rows) * cellHeight

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Lume"
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        window.minSize = NSSize(width: 80 * cellWidth, height: 24 * cellHeight)
        self.window = window

        do {
            try session.start()
        } catch {
            NSLog("[Lume] Failed to start session: %@", "\(error)")
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

extension AppDelegate: TerminalSessionDelegate {
    func terminalSessionDidUpdateState(_ session: TerminalSession) {
        DispatchQueue.main.async { [weak self] in
            self?.terminalView?.refresh()
        }
    }

    func terminalSessionDidClose(_ session: TerminalSession) {
        DispatchQueue.main.async {
            NSApp.terminate(nil)
        }
    }

    func terminalSessionDidUpdateTitle(_ session: TerminalSession, title: String) {
        DispatchQueue.main.async { [weak self] in
            self?.window?.title = title
        }
    }
}

// Entry point
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
