import Foundation

public final class TerminalState: @unchecked Sendable {
    private let lock = NSLock()

    public private(set) var columns: Int
    public private(set) var rows: Int
    public private(set) var cursorX: Int = 0
    public private(set) var cursorY: Int = 0
    public private(set) var cursorVisible: Bool = true
    public var windowTitle: String = "Lume"
    public var bracketedPasteMode: Bool = false
    public private(set) var dirtyLines: Set<Int> = []

    private var grid: [[Cell]]
    private var scrollback: [[Cell]] = []
    public var maxScrollback: Int = 10_000
    public private(set) var scrollTop: Int = 0
    public private(set) var scrollBottom: Int

    private var alternateGrid: [[Cell]]?
    private var savedMainCursorX: Int = 0
    private var savedMainCursorY: Int = 0
    private var savedCursorX: Int = 0
    private var savedCursorY: Int = 0

    private var pen: Cell = Cell()
    private var isAlternateScreen: Bool = false

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
        self.scrollBottom = rows - 1
        self.grid = Self.makeGrid(columns: columns, rows: rows)
    }

    // MARK: - Thread-safe reads

    public func cellAt(row: Int, col: Int) -> Cell {
        lock.lock()
        defer { lock.unlock() }
        guard row >= 0, row < rows, col >= 0, col < columns else { return Cell() }
        return grid[row][col]
    }

    public func line(at row: Int) -> [Cell] {
        lock.lock()
        defer { lock.unlock() }
        guard row >= 0, row < rows else { return Array(repeating: Cell(), count: columns) }
        return grid[row]
    }

    public var scrollbackLines: [[Cell]] {
        lock.lock()
        defer { lock.unlock() }
        return scrollback
    }

    // MARK: - Apply action

    public func apply(_ action: VTAction) {
        lock.lock()
        defer { lock.unlock() }
        switch action {
        case .print(let ch):
            handlePrint(ch)
        case .carriageReturn:
            cursorX = 0
        case .lineFeed:
            handleLineFeed()
        case .backspace:
            cursorX = max(0, cursorX - 1)
        case .tab:
            cursorX = min(columns - 1, (cursorX / 8 + 1) * 8)
        case .bell:
            break
        case .cursorUp(let n):
            cursorY = max(scrollTop, cursorY - n)
        case .cursorDown(let n):
            cursorY = min(scrollBottom, cursorY + n)
        case .cursorForward(let n):
            cursorX = min(columns - 1, cursorX + n)
        case .cursorBackward(let n):
            cursorX = max(0, cursorX - n)
        case .cursorPosition(let row, let col):
            cursorY = min(rows - 1, max(0, row - 1))
            cursorX = min(columns - 1, max(0, col - 1))
        case .cursorCharAbsolute(let col):
            cursorX = min(columns - 1, max(0, col - 1))
        case .cursorLineAbsolute(let row):
            cursorY = min(rows - 1, max(0, row - 1))
        case .eraseInDisplay(let mode):
            handleEraseInDisplay(mode)
        case .eraseInLine(let mode):
            handleEraseInLine(mode)
        case .sgr(let params):
            handleSGR(params)
        case .scrollUp(let n):
            for _ in 0..<n { scrollRegionUp() }
        case .scrollDown(let n):
            for _ in 0..<n { scrollRegionDown() }
        case .setScrollRegion(let top, let bottom):
            scrollTop = max(0, top - 1)
            scrollBottom = min(rows - 1, bottom - 1)
            cursorX = 0
            cursorY = 0
        case .setMode(let mode, let enable):
            handleSetMode(mode, enable)
        case .setWindowTitle(let title):
            windowTitle = title
        case .index:
            handleLineFeed()
        case .reverseIndex:
            handleReverseIndex()
        case .designateCharset:
            break
        case .saveCursor:
            savedCursorX = cursorX
            savedCursorY = cursorY
        case .restoreCursor:
            cursorX = savedCursorX
            cursorY = savedCursorY
        }
    }

    // MARK: - Resize

    public func resize(columns newCols: Int, rows newRows: Int) {
        lock.lock()
        defer { lock.unlock() }
        var newGrid = Self.makeGrid(columns: newCols, rows: newRows)
        let copyRows = min(rows, newRows)
        let copyCols = min(columns, newCols)
        for r in 0..<copyRows {
            for c in 0..<copyCols {
                newGrid[r][c] = grid[r][c]
            }
        }
        grid = newGrid
        columns = newCols
        rows = newRows
        scrollBottom = newRows - 1
        scrollTop = 0
        cursorX = min(cursorX, newCols - 1)
        cursorY = min(cursorY, newRows - 1)
    }

    // MARK: - Private helpers

    private static func makeGrid(columns: Int, rows: Int) -> [[Cell]] {
        return (0..<rows).map { _ in Array(repeating: Cell(), count: columns) }
    }

    private func blankLine() -> [Cell] {
        return Array(repeating: Cell(), count: columns)
    }

    private func handlePrint(_ ch: Character) {
        if cursorX >= columns {
            cursorX = 0
            handleLineFeed()
        }
        var cell = pen
        cell.character = ch
        grid[cursorY][cursorX] = cell
        dirtyLines.insert(cursorY)
        cursorX += 1
    }

    private func handleLineFeed() {
        if cursorY == scrollBottom {
            scrollRegionUp()
        } else {
            cursorY += 1
        }
        dirtyLines.insert(cursorY)
    }

    private func scrollRegionUp() {
        let removedLine = grid[scrollTop]
        if !isAlternateScreen && scrollTop == 0 {
            scrollback.append(removedLine)
            if scrollback.count > maxScrollback {
                scrollback.removeFirst()
            }
        }
        grid.remove(at: scrollTop)
        grid.insert(blankLine(), at: scrollBottom)
        for r in scrollTop...scrollBottom {
            dirtyLines.insert(r)
        }
    }

    private func scrollRegionDown() {
        grid.remove(at: scrollBottom)
        grid.insert(blankLine(), at: scrollTop)
        for r in scrollTop...scrollBottom {
            dirtyLines.insert(r)
        }
    }

    private func handleEraseInDisplay(_ mode: Int) {
        switch mode {
        case 0: // from cursor to end
            for c in cursorX..<columns { grid[cursorY][c].reset() }
            for r in (cursorY + 1)..<rows {
                for c in 0..<columns { grid[r][c].reset() }
                dirtyLines.insert(r)
            }
            dirtyLines.insert(cursorY)
        case 1: // from start to cursor
            for r in 0..<cursorY {
                for c in 0..<columns { grid[r][c].reset() }
                dirtyLines.insert(r)
            }
            for c in 0...cursorX { grid[cursorY][c].reset() }
            dirtyLines.insert(cursorY)
        case 2: // all
            for r in 0..<rows {
                for c in 0..<columns { grid[r][c].reset() }
                dirtyLines.insert(r)
            }
        default:
            break
        }
    }

    private func handleEraseInLine(_ mode: Int) {
        switch mode {
        case 0: // from cursor to end
            for c in cursorX..<columns { grid[cursorY][c].reset() }
        case 1: // from start to cursor
            for c in 0...cursorX { grid[cursorY][c].reset() }
        case 2: // whole line
            for c in 0..<columns { grid[cursorY][c].reset() }
        default:
            break
        }
        dirtyLines.insert(cursorY)
    }

    private func handleSGR(_ params: [Int]) {
        let params = params.isEmpty ? [0] : params
        var i = 0
        while i < params.count {
            let p = params[i]
            switch p {
            case 0:
                pen = Cell()
            case 1:
                pen.attributes.insert(.bold)
            case 2:
                pen.attributes.insert(.dim)
            case 3:
                pen.attributes.insert(.italic)
            case 4:
                pen.attributes.insert(.underline)
            case 7:
                pen.attributes.insert(.inverse)
            case 22:
                pen.attributes.remove(.bold)
                pen.attributes.remove(.dim)
            case 23:
                pen.attributes.remove(.italic)
            case 24:
                pen.attributes.remove(.underline)
            case 27:
                pen.attributes.remove(.inverse)
            case 30...37:
                pen.fg = .indexed(UInt8(p - 30))
            case 38:
                if i + 1 < params.count {
                    if params[i + 1] == 5, i + 2 < params.count {
                        pen.fg = .indexed(UInt8(params[i + 2]))
                        i += 2
                    } else if params[i + 1] == 2, i + 4 < params.count {
                        pen.fg = .rgb(UInt8(params[i + 2]), UInt8(params[i + 3]), UInt8(params[i + 4]))
                        i += 4
                    }
                }
            case 39:
                pen.fg = .default
            case 40...47:
                pen.bg = .indexed(UInt8(p - 40))
            case 48:
                if i + 1 < params.count {
                    if params[i + 1] == 5, i + 2 < params.count {
                        pen.bg = .indexed(UInt8(params[i + 2]))
                        i += 2
                    } else if params[i + 1] == 2, i + 4 < params.count {
                        pen.bg = .rgb(UInt8(params[i + 2]), UInt8(params[i + 3]), UInt8(params[i + 4]))
                        i += 4
                    }
                }
            case 49:
                pen.bg = .default
            case 90...97:
                pen.fg = .indexed(UInt8(p - 90 + 8))
            case 100...107:
                pen.bg = .indexed(UInt8(p - 100 + 8))
            default:
                break
            }
            i += 1
        }
    }

    private func handleSetMode(_ mode: Int, _ enable: Bool) {
        switch mode {
        case 25:
            cursorVisible = enable
        case 1049:
            if enable {
                savedMainCursorX = cursorX
                savedMainCursorY = cursorY
                alternateGrid = grid
                grid = Self.makeGrid(columns: columns, rows: rows)
                cursorX = 0
                cursorY = 0
                isAlternateScreen = true
            } else {
                if let main = alternateGrid {
                    grid = main
                }
                alternateGrid = nil
                cursorX = savedMainCursorX
                cursorY = savedMainCursorY
                isAlternateScreen = false
            }
        case 2004:
            bracketedPasteMode = enable
        default:
            break
        }
    }

    private func handleReverseIndex() {
        if cursorY == scrollTop {
            scrollRegionDown()
        } else {
            cursorY -= 1
        }
    }

    // MARK: - Text extraction for search

    /// Extract plain text for a given grid row (0-based). Returns a string of `columns` characters.
    public func textForRow(_ row: Int) -> String {
        lock.lock()
        defer { lock.unlock() }
        guard row >= 0, row < rows else { return String(repeating: " ", count: columns) }
        return String(grid[row].map { $0.character })
    }

    /// Extract plain text for a scrollback row (0-based from oldest).
    public func textForScrollbackRow(_ index: Int) -> String {
        lock.lock()
        defer { lock.unlock() }
        guard index >= 0, index < scrollback.count else { return "" }
        return String(scrollback[index].map { $0.character })
    }

    /// Total number of scrollback lines.
    public var scrollbackCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return scrollback.count
    }
}
