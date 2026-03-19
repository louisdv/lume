import AppKit
import CoreText
import Terminal
import Config

// MARK: - Selection

private struct CellPosition: Comparable {
    var row: Int
    var col: Int

    static func < (lhs: CellPosition, rhs: CellPosition) -> Bool {
        if lhs.row != rhs.row { return lhs.row < rhs.row }
        return lhs.col < rhs.col
    }
}

// MARK: - TerminalNSView

public class TerminalNSView: NSView {

    public weak var session: TerminalSession?

    private var font: NSFont
    public private(set) var cellWidth: CGFloat
    public private(set) var cellHeight: CGFloat
    private var ascent: CGFloat

    private var selectionStart: CellPosition?
    private var selectionEnd: CellPosition?
    private var clickCount: Int = 0

    public var scrollOffset: Int = 0

    public var theme: Theme = Theme.builtin(named: "lume-light")! {
        didSet {
            cachedFG = nil
            cachedBG = nil
            cachedAnsi = nil
            needsDisplay = true
        }
    }
    public var cursorStyle: CursorStyle = .block
    public var cursorBlink: Bool = false

    public var searchMatches: [SearchMatch] = [] {
        didSet { needsDisplay = true }
    }
    public var currentMatchIndex: Int = -1 {
        didSet { needsDisplay = true }
    }

    override public var isFlipped: Bool { true }
    override public var acceptsFirstResponder: Bool { true }
    override public func becomeFirstResponder() -> Bool { true }
    override public var canBecomeKeyView: Bool { true }

    public init(font providedFont: NSFont? = nil) {
        let f = providedFont ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        self.font = f

        let ctFont = f as CTFont
        self.ascent = CTFontGetAscent(ctFont)
        let descent = CTFontGetDescent(ctFont)
        let leading = CTFontGetLeading(ctFont)
        self.cellHeight = ceil(self.ascent + descent + leading)

        // Measure cell width using 'M'
        let attrStr = NSAttributedString(string: "M", attributes: [.font: f])
        let line = CTLineCreateWithAttributedString(attrStr)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        self.cellWidth = ceil(bounds.width)

        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - Public

    public func refresh() {
        needsDisplay = true
    }

    // MARK: - Theme Color Resolution

    private static let cubeValues: [UInt8] = [0x00, 0x5F, 0x87, 0xAF, 0xD7, 0xFF]

    private func nsColorFromHex(_ hex: String) -> NSColor {
        guard let (r, g, b) = Theme.parseHex(hex) else {
            return NSColor.white
        }
        return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    private var cachedFG: NSColor?
    private var cachedBG: NSColor?
    private var cachedAnsi: [NSColor]?

    private func themeColors() -> (fg: NSColor, bg: NSColor, ansi: [NSColor]) {
        if let fg = cachedFG, let bg = cachedBG, let ansi = cachedAnsi {
            return (fg, bg, ansi)
        }
        let fg = nsColorFromHex(theme.foreground)
        let bg = nsColorFromHex(theme.background)
        let ansi = theme.ansi.map { nsColorFromHex($0) }
        cachedFG = fg
        cachedBG = bg
        cachedAnsi = ansi
        return (fg, bg, ansi)
    }

    private func resolveColor(_ color: TerminalColor, isForeground: Bool, bold: Bool) -> NSColor {
        let (themeFG, themeBG, themeAnsi) = themeColors()
        switch color {
        case .default:
            return isForeground ? themeFG : themeBG
        case .indexed(let idx):
            var index = Int(idx)
            if bold && isForeground && index < 8 {
                index += 8
            }
            if index < 16 {
                return themeAnsi[index]
            } else if index < 232 {
                let ci = index - 16
                let r = Self.cubeValues[ci / 36]
                let g = Self.cubeValues[(ci / 6) % 6]
                let b = Self.cubeValues[ci % 6]
                return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
            } else {
                let gray = 8 + (index - 232) * 10
                let level = CGFloat(gray) / 255
                return NSColor(srgbRed: level, green: level, blue: level, alpha: 1)
            }
        case .rgb(let r, let g, let b):
            return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        }
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            window.makeFirstResponder(self)
        }
    }

    override public func resize(withOldSuperviewSize oldSize: NSSize) {
        super.resize(withOldSuperviewSize: oldSize)
        let cols = max(Int(bounds.width / cellWidth), 1)
        let rows = max(Int(bounds.height / cellHeight), 1)
        session?.resize(columns: cols, rows: rows)
    }

    // MARK: - Drawing

    override public func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let (_, themeBG, _) = themeColors()
        guard let state = session?.state else {
            themeBG.setFill()
            ctx.fill(bounds)
            return
        }

        let cols = state.columns
        let rows = state.rows
        let scrollbackLines = state.scrollbackLines
        let totalScrollback = scrollbackLines.count
        let clampedOffset = min(scrollOffset, totalScrollback)

        // Fill background
        themeBG.setFill()
        ctx.fill(bounds)

        for row in 0..<rows {
            let scrollRow = row - clampedOffset
            let line: [Cell]
            if scrollRow < 0 {
                let sbIdx = totalScrollback + scrollRow
                if sbIdx >= 0 && sbIdx < totalScrollback {
                    line = scrollbackLines[sbIdx]
                } else {
                    continue
                }
            } else {
                line = state.line(at: scrollRow)
            }

            let y = CGFloat(row) * cellHeight

            // Draw background runs
            for col in 0..<min(cols, line.count) {
                let cell = line[col]
                _ = cell.attributes.contains(.bold)
                let isInverse = cell.attributes.contains(.inverse)
                let isDim = cell.attributes.contains(.dim)

                var bgColor = resolveColor(isInverse ? cell.fg : cell.bg, isForeground: false, bold: false)
                if isDim && !isInverse && cell.bg == .default {
                    bgColor = NSColor.black
                }

                // Selection highlight
                if isSelected(row: row, col: col) {
                    bgColor = NSColor.selectedTextBackgroundColor
                }

                let isDefaultBG = (isInverse ? cell.fg : cell.bg) == .default
                if !isDefaultBG || isSelected(row: row, col: col) {
                    let rect = CGRect(x: CGFloat(col) * cellWidth, y: y, width: cellWidth, height: cellHeight)
                    ctx.setFillColor(bgColor.cgColor)
                    ctx.fill(rect)
                }
            }

            // Draw text for row
            var text = ""
            var attrs: [(Int, Cell)] = []
            for col in 0..<min(cols, line.count) {
                text.append(line[col].character)
                attrs.append((col, line[col]))
            }

            if !text.allSatisfy({ $0 == " " }) {
                drawRowText(ctx: ctx, line: line, cols: min(cols, line.count), y: y)
            }

            // Draw search highlights
            for (matchIdx, match) in searchMatches.enumerated() {
                let screenRow: Int
                let sbCount = state.scrollbackCount
                if match.line < sbCount {
                    screenRow = match.line - (sbCount - clampedOffset)
                } else {
                    screenRow = match.line - sbCount + clampedOffset
                }
                guard screenRow == row else { continue }

                let highlightColor: NSColor = matchIdx == currentMatchIndex
                    ? NSColor.orange.withAlphaComponent(0.4)
                    : NSColor.yellow.withAlphaComponent(0.25)

                let startX = CGFloat(match.range.lowerBound) * cellWidth
                let width = CGFloat(match.range.count) * cellWidth
                let highlightRect = CGRect(x: startX, y: y, width: width, height: cellHeight)
                highlightColor.setFill()
                ctx.fill(highlightRect)
            }

            // Draw cursor
            if clampedOffset == 0 && scrollRow == state.cursorY && state.cursorVisible {
                let cx = CGFloat(state.cursorX) * cellWidth
                let cursorColor = nsColorFromHex(theme.cursor)

                switch cursorStyle {
                case .block:
                    let cursorRect = CGRect(x: cx, y: y, width: cellWidth, height: cellHeight)
                    ctx.setFillColor(cursorColor.withAlphaComponent(0.7).cgColor)
                    ctx.fill(cursorRect)

                    // Draw cursor character inverted
                    if state.cursorX < line.count {
                        let ch = String(line[state.cursorX].character)
                        if ch != " " {
                            ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
                            let cursorAttrs: [NSAttributedString.Key: Any] = [
                                .font: font,
                                .foregroundColor: themeBG,
                            ]
                            let aStr = NSAttributedString(string: ch, attributes: cursorAttrs)
                            let ctLine = CTLineCreateWithAttributedString(aStr)
                            ctx.textPosition = CGPoint(x: cx, y: y + ascent)
                            CTLineDraw(ctLine, ctx)
                        }
                    }

                case .underline:
                    let underlineRect = CGRect(x: cx, y: y + cellHeight - 2, width: cellWidth, height: 2)
                    ctx.setFillColor(cursorColor.cgColor)
                    ctx.fill(underlineRect)

                case .bar:
                    let barRect = CGRect(x: cx, y: y, width: 2, height: cellHeight)
                    ctx.setFillColor(cursorColor.cgColor)
                    ctx.fill(barRect)
                }
            }
        }
    }

    private func drawRowText(ctx: CGContext, line: [Cell], cols: Int, y: CGFloat) {
        // In a flipped NSView, CoreText renders text mirrored.
        // Fix: set the text matrix to flip vertically.
        ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)

        for col in 0..<cols {
            let cell = line[col]
            let ch = String(cell.character)
            if ch == " " { continue }

            let isBold = cell.attributes.contains(.bold)
            let isInverse = cell.attributes.contains(.inverse)
            let isDim = cell.attributes.contains(.dim)
            let isItalic = cell.attributes.contains(.italic)

            var fgColor = resolveColor(isInverse ? cell.bg : cell.fg, isForeground: true, bold: isBold)
            if isDim {
                fgColor = fgColor.withAlphaComponent(0.5)
            }

            if isSelected(row: Int(y / cellHeight), col: col) {
                fgColor = NSColor.selectedTextColor
            }

            var drawFont = font
            if isBold || isItalic {
                var traits = NSFontTraitMask()
                if isBold { traits.insert(.boldFontMask) }
                if isItalic { traits.insert(.italicFontMask) }
                if let converted = NSFontManager.shared.convert(font, toHaveTrait: traits) as NSFont? {
                    drawFont = converted
                }
            }

            var attrs: [NSAttributedString.Key: Any] = [
                .font: drawFont,
                .foregroundColor: fgColor,
            ]
            if cell.attributes.contains(.underline) {
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }

            let aStr = NSAttributedString(string: ch, attributes: attrs)
            let ctLine = CTLineCreateWithAttributedString(aStr)
            let x = CGFloat(col) * cellWidth
            ctx.textPosition = CGPoint(x: x, y: y + ascent)
            CTLineDraw(ctLine, ctx)
        }
    }

    // MARK: - Selection helpers

    private func isSelected(row: Int, col: Int) -> Bool {
        guard let start = selectionStart, let end = selectionEnd else { return false }
        let lo = min(start, end)
        let hi = max(start, end)
        let pos = CellPosition(row: row, col: col)
        return pos >= lo && pos <= hi
    }

    private func cellPosition(for event: NSEvent) -> CellPosition {
        let loc = convert(event.locationInWindow, from: nil)
        let col = max(0, Int(loc.x / cellWidth))
        let row = max(0, Int(loc.y / cellHeight))
        return CellPosition(row: row, col: col)
    }

    private func selectedText() -> String? {
        guard let state = session?.state,
              let start = selectionStart,
              let end = selectionEnd else { return nil }
        let lo = min(start, end)
        let hi = max(start, end)
        var result = ""
        for row in lo.row...hi.row {
            let line = state.line(at: row)
            let startCol = (row == lo.row) ? lo.col : 0
            let endCol = (row == hi.row) ? hi.col : (state.columns - 1)
            for col in startCol...min(endCol, line.count - 1) {
                result.append(line[col].character)
            }
            if row < hi.row {
                result.append("\n")
            }
        }
        // Trim trailing whitespace per line
        let lines = result.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }.joined(separator: "\n")
    }

    // MARK: - Mouse

    override public func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        clickCount = event.clickCount
        let pos = cellPosition(for: event)

        if clickCount == 2 {
            // Word select
            selectWord(at: pos)
        } else if clickCount >= 3 {
            // Line select
            selectionStart = CellPosition(row: pos.row, col: 0)
            selectionEnd = CellPosition(row: pos.row, col: (session?.state.columns ?? 80) - 1)
        } else {
            selectionStart = pos
            selectionEnd = pos
        }
        needsDisplay = true
    }

    override public func mouseDragged(with event: NSEvent) {
        selectionEnd = cellPosition(for: event)
        needsDisplay = true
    }

    private func selectWord(at pos: CellPosition) {
        guard let state = session?.state else { return }
        let line = state.line(at: pos.row)
        let col = min(pos.col, line.count - 1)
        guard col >= 0 else { return }

        let isWordChar: (Character) -> Bool = { c in
            c.isLetter || c.isNumber || c == "_" || c == "-" || c == "."
        }

        var lo = col
        while lo > 0 && isWordChar(line[lo - 1].character) { lo -= 1 }
        var hi = col
        while hi < line.count - 1 && isWordChar(line[hi + 1].character) { hi += 1 }
        selectionStart = CellPosition(row: pos.row, col: lo)
        selectionEnd = CellPosition(row: pos.row, col: hi)
    }

    // MARK: - Keyboard

    override public func keyDown(with event: NSEvent) {
        NSLog("[Lume] keyDown: keyCode=%d chars=%@ modifiers=%lu", event.keyCode, event.characters ?? "nil", event.modifierFlags.rawValue)

        // Cmd+C — copy
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "c" {
            copySelection()
            return
        }

        // Cmd+V — paste
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "v" {
            pasteFromClipboard()
            return
        }

        // Let system handle other Cmd+ shortcuts
        if event.modifierFlags.contains(.command) {
            super.keyDown(with: event)
            return
        }

        // Ctrl+key
        if event.modifierFlags.contains(.control),
           let chars = event.charactersIgnoringModifiers,
           let scalar = chars.unicodeScalars.first {
            let val = scalar.value
            if val >= UInt32(Character("a").asciiValue!), val <= UInt32(Character("z").asciiValue!) {
                let code = UInt8(val - UInt32(Character("a").asciiValue!) + 1)
                session?.sendInput(Data([code]))
                return
            }
        }

        // Special keys
        let specialKey = event.specialKey
        switch event.keyCode {
        case 36: // Return
            session?.sendInput(Data([0x0D]))
            return
        case 51: // Backspace
            session?.sendInput(Data([0x7F]))
            return
        case 48: // Tab
            session?.sendInput(Data([0x09]))
            return
        case 53: // Escape
            session?.sendInput(Data([0x1B]))
            return
        default:
            break
        }

        if let sk = specialKey {
            switch sk {
            case .upArrow:
                session?.sendInput("\u{1b}[A")
                return
            case .downArrow:
                session?.sendInput("\u{1b}[B")
                return
            case .rightArrow:
                session?.sendInput("\u{1b}[C")
                return
            case .leftArrow:
                session?.sendInput("\u{1b}[D")
                return
            case .home:
                session?.sendInput("\u{1b}[H")
                return
            case .end:
                session?.sendInput("\u{1b}[F")
                return
            case .pageUp:
                session?.sendInput("\u{1b}[5~")
                return
            case .pageDown:
                session?.sendInput("\u{1b}[6~")
                return
            case .deleteForward:
                session?.sendInput("\u{1b}[3~")
                return
            default:
                break
            }
        }

        // Regular characters — send directly to PTY
        if let chars = event.characters, !chars.isEmpty {
            NSLog("[Lume] sending chars: %@", chars)
            session?.sendInput(chars)
            return
        }

        // Fallback for IME
        interpretKeyEvents([event])
    }

    // MARK: - Text Input

    @objc public func doCommandBySelector(_ selector: Selector) {
        // Swallow unhandled commands to prevent system beep
        NSLog("[Lume] doCommandBySelector: %@", NSStringFromSelector(selector))
    }

    // interpretKeyEvents dispatches here for printable characters
    override public func insertText(_ insertString: Any) {
        NSLog("[Lume] insertText called")
        if let str = insertString as? String {
            session?.sendInput(str)
        } else if let attrStr = insertString as? NSAttributedString {
            session?.sendInput(attrStr.string)
        }
    }

    // MARK: - Copy / Paste

    private func copySelection() {
        guard let text = selectedText(), !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func pasteFromClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        if session?.state.bracketedPasteMode == true {
            session?.sendInput("\u{1b}[200~")
            session?.sendInput(text)
            session?.sendInput("\u{1b}[201~")
        } else {
            session?.sendInput(text)
        }
    }

    // MARK: - Scroll

    override public func scrollWheel(with event: NSEvent) {
        let delta = Int(-event.scrollingDeltaY)
        let totalScrollback = session?.state.scrollbackLines.count ?? 0
        scrollOffset = max(0, min(totalScrollback, scrollOffset + delta))
        needsDisplay = true
    }
}
