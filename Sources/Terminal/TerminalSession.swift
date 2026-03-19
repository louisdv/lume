import Foundation

public protocol TerminalSessionDelegate: AnyObject {
    func terminalSessionDidUpdateState(_ session: TerminalSession)
    func terminalSessionDidClose(_ session: TerminalSession)
    func terminalSessionDidUpdateTitle(_ session: TerminalSession, title: String)
}

public final class TerminalSession {
    public let state: TerminalState
    public weak var delegate: TerminalSessionDelegate?

    private var pty: PTY?
    private let parser: VTParser
    private let ioQueue = DispatchQueue(label: "com.lume.pty.io")

    private var pendingUpdate = false
    private let updateTimer: DispatchSourceTimer

    public init(columns: Int, rows: Int) {
        self.state = TerminalState(columns: columns, rows: rows)
        let state = self.state

        self.parser = VTParser { action in
            state.apply(action)
        }

        updateTimer = DispatchSource.makeTimerSource(queue: .main)
        updateTimer.schedule(deadline: .now(), repeating: .milliseconds(16))
        updateTimer.setEventHandler { [weak self] in
            self?.flushUpdates()
        }
        updateTimer.resume()
    }

    public func start() throws {
        let pty = try PTY(columns: UInt16(state.columns), rows: UInt16(state.rows))
        self.pty = pty
        pty.startReading(queue: ioQueue) { [weak self] data in
            guard let self else { return }
            self.parser.feed(Array(data))
            self.pendingUpdate = true
        }
    }

    public func sendInput(_ data: Data) {
        pty?.write(data)
    }

    public func sendInput(_ string: String) {
        if let data = string.data(using: .utf8) {
            sendInput(data)
        }
    }

    public func resize(columns: Int, rows: Int) {
        state.resize(columns: columns, rows: rows)
        pty?.resize(columns: UInt16(columns), rows: UInt16(rows))
    }

    public func close() {
        updateTimer.cancel()
        pty?.close()
        pty = nil
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.terminalSessionDidClose(self)
        }
    }

    private func flushUpdates() {
        guard pendingUpdate else { return }
        pendingUpdate = false
        delegate?.terminalSessionDidUpdateState(self)
    }

    deinit {
        updateTimer.cancel()
        pty?.close()
    }
}
