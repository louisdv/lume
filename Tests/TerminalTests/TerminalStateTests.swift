import Testing
@testable import Terminal

struct TerminalStateTests {

    // MARK: - Initial State

    @Test func initialState() {
        let state = TerminalState(columns: 80, rows: 24)
        #expect(state.columns == 80)
        #expect(state.rows == 24)
        #expect(state.cursorX == 0)
        #expect(state.cursorY == 0)
        #expect(state.cursorVisible)
        #expect(state.windowTitle == "Lume")
        #expect(!state.bracketedPasteMode)
    }

    @Test func initialGrid() {
        let state = TerminalState(columns: 4, rows: 3)
        let line = state.line(at: 0)
        #expect(line.count == 4)
        #expect(line[0].character == " ")
    }

    // MARK: - Print

    @Test func printCharacter() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        #expect(state.cellAt(row: 0, col: 0).character == "A")
        #expect(state.cursorX == 1)
        #expect(state.cursorY == 0)
    }

    @Test func printMultipleCharacters() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("H"))
        state.apply(.print("i"))
        #expect(state.cellAt(row: 0, col: 0).character == "H")
        #expect(state.cellAt(row: 0, col: 1).character == "i")
        #expect(state.cursorX == 2)
    }

    @Test func lineWrap() {
        let state = TerminalState(columns: 3, rows: 3)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        // After printing at last column, cursor wraps on next print
        state.apply(.print("D"))
        #expect(state.cellAt(row: 0, col: 0).character == "A")
        #expect(state.cellAt(row: 0, col: 2).character == "C")
        #expect(state.cellAt(row: 1, col: 0).character == "D")
        #expect(state.cursorX == 1)
        #expect(state.cursorY == 1)
    }

    // MARK: - Carriage Return

    @Test func carriageReturn() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.carriageReturn)
        #expect(state.cursorX == 0)
        #expect(state.cursorY == 0)
    }

    // MARK: - Line Feed

    @Test func lineFeed() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.lineFeed)
        #expect(state.cursorY == 1)
        #expect(state.cursorX == 0)
    }

    @Test func lineFeedAtBottom() {
        let state = TerminalState(columns: 4, rows: 3)
        state.apply(.print("X"))
        // Move to bottom row
        state.apply(.lineFeed)
        state.apply(.lineFeed)
        // Now at row 2 (last row). Another LF should scroll.
        state.apply(.lineFeed)
        #expect(state.cursorY == 2)
        // "X" should have scrolled into scrollback
        #expect(state.cellAt(row: 0, col: 0).character == " ")
    }

    @Test func lineFeedScrollsToScrollback() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("A"))
        state.apply(.lineFeed)
        state.apply(.print("B"))
        state.apply(.lineFeed)
        // Row with "A" scrolled to scrollback
        let scrollback = state.scrollbackLines
        #expect(scrollback.count == 1)
        #expect(scrollback[0][0].character == "A")
    }

    // MARK: - Backspace

    @Test func backspace() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.backspace)
        #expect(state.cursorX == 1)
    }

    @Test func backspaceAtZero() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.backspace)
        #expect(state.cursorX == 0)
    }

    // MARK: - Tab

    @Test func tab() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.tab)
        #expect(state.cursorX == 8)
    }

    @Test func tabFromMiddle() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.tab)
        #expect(state.cursorX == 8)
    }

    @Test func tabNearEnd() {
        let state = TerminalState(columns: 10, rows: 1)
        state.apply(.cursorPosition(row: 1, col: 9))
        state.apply(.tab)
        #expect(state.cursorX == 9) // clamped to columns - 1
    }

    // MARK: - Cursor Movement

    @Test func cursorUp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 5, col: 1))
        state.apply(.cursorUp(2))
        #expect(state.cursorY == 2)
    }

    @Test func cursorUpClamp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorUp(100))
        #expect(state.cursorY == 0)
    }

    @Test func cursorDown() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorDown(3))
        #expect(state.cursorY == 3)
    }

    @Test func cursorDownClamp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorDown(100))
        #expect(state.cursorY == 23)
    }

    @Test func cursorForward() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorForward(5))
        #expect(state.cursorX == 5)
    }

    @Test func cursorForwardClamp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorForward(200))
        #expect(state.cursorX == 79)
    }

    @Test func cursorBackward() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorForward(10))
        state.apply(.cursorBackward(3))
        #expect(state.cursorX == 7)
    }

    @Test func cursorBackwardClamp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorBackward(100))
        #expect(state.cursorX == 0)
    }

    @Test func cursorPosition() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 5, col: 10))
        #expect(state.cursorY == 4) // 1-based to 0-based
        #expect(state.cursorX == 9)
    }

    @Test func cursorPositionClamp() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 100, col: 200))
        #expect(state.cursorY == 23)
        #expect(state.cursorX == 79)
    }

    @Test func cursorCharAbsolute() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorCharAbsolute(15))
        #expect(state.cursorX == 14) // 1-based
    }

    @Test func cursorLineAbsolute() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorLineAbsolute(10))
        #expect(state.cursorY == 9) // 1-based
    }

    // MARK: - Erase

    @Test func eraseInDisplayAll() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.eraseInDisplay(2))
        #expect(state.cellAt(row: 0, col: 0).character == " ")
        #expect(state.cellAt(row: 0, col: 1).character == " ")
    }

    @Test func eraseInDisplayFromCursor() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        state.apply(.print("D"))
        state.apply(.cursorPosition(row: 1, col: 2))
        state.apply(.eraseInDisplay(0))
        #expect(state.cellAt(row: 0, col: 0).character == "A")
        #expect(state.cellAt(row: 0, col: 1).character == " ")
        #expect(state.cellAt(row: 0, col: 2).character == " ")
    }

    @Test func eraseInDisplayToCursor() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        state.apply(.print("D"))
        state.apply(.cursorPosition(row: 1, col: 3))
        state.apply(.eraseInDisplay(1))
        #expect(state.cellAt(row: 0, col: 0).character == " ")
        #expect(state.cellAt(row: 0, col: 1).character == " ")
        #expect(state.cellAt(row: 0, col: 2).character == " ")
        #expect(state.cellAt(row: 0, col: 3).character == "D")
    }

    @Test func eraseInLineRight() {
        let state = TerminalState(columns: 4, rows: 1)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        state.apply(.print("D"))
        state.apply(.cursorPosition(row: 1, col: 2))
        state.apply(.eraseInLine(0))
        #expect(state.cellAt(row: 0, col: 0).character == "A")
        #expect(state.cellAt(row: 0, col: 1).character == " ")
        #expect(state.cellAt(row: 0, col: 2).character == " ")
    }

    @Test func eraseInLineLeft() {
        let state = TerminalState(columns: 4, rows: 1)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        state.apply(.print("D"))
        state.apply(.cursorPosition(row: 1, col: 3))
        state.apply(.eraseInLine(1))
        #expect(state.cellAt(row: 0, col: 0).character == " ")
        #expect(state.cellAt(row: 0, col: 1).character == " ")
        #expect(state.cellAt(row: 0, col: 2).character == " ")
        #expect(state.cellAt(row: 0, col: 3).character == "D")
    }

    @Test func eraseInLineAll() {
        let state = TerminalState(columns: 4, rows: 1)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.print("C"))
        state.apply(.print("D"))
        state.apply(.eraseInLine(2))
        for col in 0..<4 {
            #expect(state.cellAt(row: 0, col: col).character == " ")
        }
    }

    // MARK: - SGR

    @Test func sgrBold() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([1]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes.contains(.bold))
    }

    @Test func sgrDim() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([2]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes.contains(.dim))
    }

    @Test func sgrItalic() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([3]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes.contains(.italic))
    }

    @Test func sgrUnderline() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([4]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes.contains(.underline))
    }

    @Test func sgrInverse() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([7]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes.contains(.inverse))
    }

    @Test func sgrReset() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([1]))
        state.apply(.sgr([0]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).attributes == [])
    }

    @Test func sgrUnbold() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([1]))
        state.apply(.sgr([22]))
        state.apply(.print("X"))
        #expect(!state.cellAt(row: 0, col: 0).attributes.contains(.bold))
        #expect(!state.cellAt(row: 0, col: 0).attributes.contains(.dim))
    }

    @Test func sgrUnitalic() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([3]))
        state.apply(.sgr([23]))
        state.apply(.print("X"))
        #expect(!state.cellAt(row: 0, col: 0).attributes.contains(.italic))
    }

    @Test func sgrUnunderline() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([4]))
        state.apply(.sgr([24]))
        state.apply(.print("X"))
        #expect(!state.cellAt(row: 0, col: 0).attributes.contains(.underline))
    }

    @Test func sgrUninverse() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([7]))
        state.apply(.sgr([27]))
        state.apply(.print("X"))
        #expect(!state.cellAt(row: 0, col: 0).attributes.contains(.inverse))
    }

    @Test func sgrForegroundColor() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([31])) // red
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).fg == .indexed(1))
    }

    @Test func sgrBackgroundColor() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([42])) // green bg
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).bg == .indexed(2))
    }

    @Test func sgrDefaultFg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([31]))
        state.apply(.sgr([39]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).fg == .default)
    }

    @Test func sgrDefaultBg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([42]))
        state.apply(.sgr([49]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).bg == .default)
    }

    @Test func sgr256Color() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([38, 5, 200]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).fg == .indexed(200))
    }

    @Test func sgr256ColorBg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([48, 5, 100]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).bg == .indexed(100))
    }

    @Test func sgrTrueColor() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([38, 2, 255, 128, 64]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).fg == .rgb(255, 128, 64))
    }

    @Test func sgrTrueColorBg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([48, 2, 10, 20, 30]))
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).bg == .rgb(10, 20, 30))
    }

    @Test func sgrBrightFg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([91])) // bright red
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).fg == .indexed(9))
    }

    @Test func sgrBrightBg() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.sgr([102])) // bright green bg
        state.apply(.print("X"))
        #expect(state.cellAt(row: 0, col: 0).bg == .indexed(10))
    }

    // MARK: - Alternate Screen

    @Test func alternateScreen() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("M"))
        state.apply(.setMode(1049, true))
        // Alternate screen is blank
        #expect(state.cellAt(row: 0, col: 0).character == " ")
        state.apply(.print("A"))
        state.apply(.setMode(1049, false))
        // Back to main screen
        #expect(state.cellAt(row: 0, col: 0).character == "M")
    }

    // MARK: - Scrollback

    @Test func scrollbackMaxLimit() {
        let state = TerminalState(columns: 2, rows: 1)
        state.maxScrollback = 3
        for i in 0..<5 {
            state.apply(.print(Character("\(i)")))
            state.apply(.carriageReturn)
            state.apply(.lineFeed)
        }
        #expect(state.scrollbackLines.count == 3)
    }

    // MARK: - Resize

    @Test func resize() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.print("A"))
        state.resize(columns: 6, rows: 3)
        #expect(state.columns == 6)
        #expect(state.rows == 3)
        #expect(state.cellAt(row: 0, col: 0).character == "A")
    }

    @Test func resizeClampsCoursor() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 20, col: 70))
        state.resize(columns: 10, rows: 5)
        #expect(state.cursorX <= 9)
        #expect(state.cursorY <= 4)
    }

    // MARK: - Save / Restore Cursor

    @Test func saveRestoreCursor() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 5, col: 10))
        state.apply(.saveCursor)
        state.apply(.cursorPosition(row: 1, col: 1))
        state.apply(.restoreCursor)
        #expect(state.cursorX == 9)
        #expect(state.cursorY == 4)
    }

    // MARK: - Cursor Visibility

    @Test func cursorVisibility() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.setMode(25, false))
        #expect(!state.cursorVisible)
        state.apply(.setMode(25, true))
        #expect(state.cursorVisible)
    }

    // MARK: - Bracketed Paste

    @Test func bracketedPasteMode() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.setMode(2004, true))
        #expect(state.bracketedPasteMode)
        state.apply(.setMode(2004, false))
        #expect(!state.bracketedPasteMode)
    }

    // MARK: - Window Title

    @Test func setWindowTitle() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.setWindowTitle("hello"))
        #expect(state.windowTitle == "hello")
    }

    // MARK: - Scroll Region

    @Test func scrollUp() {
        let state = TerminalState(columns: 4, rows: 3)
        state.apply(.print("A"))
        state.apply(.carriageReturn)
        state.apply(.lineFeed)
        state.apply(.print("B"))
        state.apply(.carriageReturn)
        state.apply(.lineFeed)
        state.apply(.print("C"))
        state.apply(.scrollUp(1))
        #expect(state.cellAt(row: 0, col: 0).character == "B")
        #expect(state.cellAt(row: 1, col: 0).character == "C")
        #expect(state.cellAt(row: 2, col: 0).character == " ")
    }

    @Test func scrollDown() {
        let state = TerminalState(columns: 4, rows: 3)
        state.apply(.print("A"))
        state.apply(.carriageReturn)
        state.apply(.lineFeed)
        state.apply(.print("B"))
        state.apply(.carriageReturn)
        state.apply(.lineFeed)
        state.apply(.print("C"))
        state.apply(.scrollDown(1))
        #expect(state.cellAt(row: 0, col: 0).character == " ")
        #expect(state.cellAt(row: 1, col: 0).character == "A")
        #expect(state.cellAt(row: 2, col: 0).character == "B")
    }

    @Test func setScrollRegion() {
        let state = TerminalState(columns: 4, rows: 5)
        state.apply(.setScrollRegion(top: 2, bottom: 4))
        #expect(state.scrollTop == 1)
        #expect(state.scrollBottom == 3)
    }

    // MARK: - Index / Reverse Index

    @Test func indexAction() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.index)
        #expect(state.cursorY == 1)
    }

    @Test func reverseIndex() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.cursorPosition(row: 3, col: 1))
        state.apply(.reverseIndex)
        #expect(state.cursorY == 1)
    }

    @Test func reverseIndexAtTop() {
        let state = TerminalState(columns: 4, rows: 3)
        state.apply(.print("A"))
        state.apply(.reverseIndex)
        #expect(state.cursorY == 0)
        // Should have scrolled down
        #expect(state.cellAt(row: 1, col: 0).character == "A")
    }

    // MARK: - Dirty Lines

    @Test func dirtyLinesTracking() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("X"))
        #expect(state.dirtyLines.contains(0))
    }

    // MARK: - Alternate screen does not add to scrollback

    @Test func alternateScreenNoScrollback() {
        let state = TerminalState(columns: 4, rows: 2)
        state.apply(.setMode(1049, true))
        state.apply(.print("X"))
        state.apply(.lineFeed)
        state.apply(.lineFeed) // scroll in alt screen
        #expect(state.scrollbackLines.isEmpty)
        state.apply(.setMode(1049, false))
    }
}
