import Foundation
import CTerminal

public final class PTY {
    public let masterFD: Int32
    public let childPID: pid_t
    private var dispatchIO: DispatchIO?
    private var isClosed = false

    public init(columns: UInt16, rows: UInt16, environment: [String: String] = [:]) throws {
        var winSize = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)
        var masterFD: Int32 = -1
        let pid = forkpty(&masterFD, nil, nil, &winSize)
        guard pid >= 0 else { throw PTYError.forkFailed(errno: errno) }

        if pid == 0 {
            var env = ProcessInfo.processInfo.environment
            env["TERM"] = "xterm-256color"
            env["LANG"] = "en_US.UTF-8"
            for (key, value) in environment { env[key] = value }
            let envp = env.map { "\($0.key)=\($0.value)" }
            let cEnvp = envp.map { strdup($0) } + [nil]
            defer { cEnvp.forEach { free($0) } }
            let shell = env["SHELL"] ?? "/bin/zsh"
            let cShell = strdup(shell)
            defer { free(cShell) }
            let argv: [UnsafeMutablePointer<CChar>?] = [cShell, strdup("-l"), nil]
            defer { argv.dropFirst().forEach { free($0) } }
            execve(shell, argv, cEnvp)
            _exit(1)
        }

        self.masterFD = masterFD
        self.childPID = pid
    }

    public func startReading(queue: DispatchQueue, handler: @escaping (Data) -> Void) {
        let io = DispatchIO(type: .stream, fileDescriptor: masterFD, queue: queue) { [weak self] _ in
            self?.close()
        }
        io.setLimit(lowWater: 1)
        io.read(offset: 0, length: Int.max, queue: queue) { done, data, error in
            if let data = data, !data.isEmpty {
                handler(Data(data))
            }
            if done || error != 0 {
                io.close()
            }
        }
        self.dispatchIO = io
    }

    public func write(_ data: Data) {
        guard !isClosed else { return }
        data.withUnsafeBytes { bufferPointer in
            guard let baseAddress = bufferPointer.baseAddress else { return }
            let ptr = baseAddress.assumingMemoryBound(to: UInt8.self)
            var remaining = data.count
            var offset = 0
            while remaining > 0 {
                let written = Darwin.write(masterFD, ptr + offset, remaining)
                if written <= 0 { break }
                offset += written
                remaining -= written
            }
        }
    }

    public func resize(columns: UInt16, rows: UInt16) {
        guard !isClosed else { return }
        var winSize = winsize(ws_row: rows, ws_col: columns, ws_xpixel: 0, ws_ypixel: 0)
        _ = ioctl(masterFD, TIOCSWINSZ, &winSize)
        kill(childPID, SIGWINCH)
    }

    public func close() {
        guard !isClosed else { return }
        isClosed = true
        dispatchIO?.close()
        dispatchIO = nil
        Darwin.close(masterFD)
        kill(childPID, SIGHUP)
        var status: Int32 = 0
        waitpid(childPID, &status, 0)
    }

    deinit { close() }
}

public enum PTYError: Error {
    case forkFailed(errno: Int32)
}
