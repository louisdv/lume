import Testing
@testable import Terminal

struct VTParserTests {
    // MARK: - Ground state

    @Test func printableASCII() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("Hello".utf8))
        #expect(actions == [.print("H"), .print("e"), .print("l"), .print("l"), .print("o")])
    }

    @Test func carriageReturn() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x0D])
        #expect(actions == [.carriageReturn])
    }

    @Test func lineFeed() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x0A])
        #expect(actions == [.lineFeed])
    }

    @Test func verticalTabAndFormFeedAsLineFeed() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x0B, 0x0C])
        #expect(actions == [.lineFeed, .lineFeed])
    }

    @Test func backspace() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x08])
        #expect(actions == [.backspace])
    }

    @Test func tab() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x09])
        #expect(actions == [.tab])
    }

    @Test func bell() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed([0x07])
        #expect(actions == [.bell])
    }

    @Test func utf8TwoByte() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // "é" is U+00E9 = 0xC3 0xA9
        parser.feed([0xC3, 0xA9])
        #expect(actions == [.print("é")])
    }

    @Test func utf8ThreeByte() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // "€" is U+20AC = 0xE2 0x82 0xAC
        parser.feed([0xE2, 0x82, 0xAC])
        #expect(actions == [.print("€")])
    }

    @Test func utf8FourByteEmoji() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // "😀" is U+1F600 = 0xF0 0x9F 0x98 0x80
        parser.feed([0xF0, 0x9F, 0x98, 0x80])
        #expect(actions == [.print("😀")])
    }

    // MARK: - CSI sequences

    @Test func cursorUp() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC [ 5 A
        parser.feed(Array("\u{1B}[5A".utf8))
        #expect(actions == [.cursorUp(5)])
    }

    @Test func cursorUpDefault() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[A".utf8))
        #expect(actions == [.cursorUp(1)])
    }

    @Test func cursorDown() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[3B".utf8))
        #expect(actions == [.cursorDown(3)])
    }

    @Test func cursorForward() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[2C".utf8))
        #expect(actions == [.cursorForward(2)])
    }

    @Test func cursorBackward() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[4D".utf8))
        #expect(actions == [.cursorBackward(4)])
    }

    @Test func cursorPositionWithParams() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC [ 10 ; 20 H
        parser.feed(Array("\u{1B}[10;20H".utf8))
        #expect(actions == [.cursorPosition(row: 10, col: 20)])
    }

    @Test func cursorPositionDefaults() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[H".utf8))
        #expect(actions == [.cursorPosition(row: 1, col: 1)])
    }

    @Test func cursorPositionF() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[5;10f".utf8))
        #expect(actions == [.cursorPosition(row: 5, col: 10)])
    }

    @Test func eraseInDisplay() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[2J".utf8))
        #expect(actions == [.eraseInDisplay(2)])
    }

    @Test func eraseInDisplayDefault() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[J".utf8))
        #expect(actions == [.eraseInDisplay(0)])
    }

    @Test func eraseInLine() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[1K".utf8))
        #expect(actions == [.eraseInLine(1)])
    }

    @Test func sgrWithParams() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC [ 1 ; 31 m
        parser.feed(Array("\u{1B}[1;31m".utf8))
        #expect(actions == [.sgr([1, 31])])
    }

    @Test func sgrReset() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[m".utf8))
        #expect(actions == [.sgr([0])])
    }

    @Test func scrollRegion() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[1;24r".utf8))
        #expect(actions == [.setScrollRegion(top: 1, bottom: 24)])
    }

    @Test func decset() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC [ ? 25 h  (show cursor)
        parser.feed(Array("\u{1B}[?25h".utf8))
        #expect(actions == [.setMode(25, true)])
    }

    @Test func decrst() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC [ ? 25 l  (hide cursor)
        parser.feed(Array("\u{1B}[?25l".utf8))
        #expect(actions == [.setMode(25, false)])
    }

    @Test func scrollUp() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[3S".utf8))
        #expect(actions == [.scrollUp(3)])
    }

    @Test func scrollDown() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[2T".utf8))
        #expect(actions == [.scrollDown(2)])
    }

    @Test func cursorCharAbsolute() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[10G".utf8))
        #expect(actions == [.cursorCharAbsolute(10)])
    }

    @Test func cursorLineAbsolute() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[5d".utf8))
        #expect(actions == [.cursorLineAbsolute(5)])
    }

    // MARK: - Escape sequences

    @Test func escIndex() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}D".utf8))
        #expect(actions == [.index])
    }

    @Test func escReverseIndex() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}M".utf8))
        #expect(actions == [.reverseIndex])
    }

    @Test func escSaveCursor() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}7".utf8))
        #expect(actions == [.saveCursor])
    }

    @Test func escRestoreCursor() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}8".utf8))
        #expect(actions == [.restoreCursor])
    }

    @Test func escDesignateCharset() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // ESC ( B — designate US ASCII to G0
        parser.feed(Array("\u{1B}(B".utf8))
        #expect(actions == [.designateCharset])
    }

    // MARK: - OSC sequences

    @Test func oscWindowTitleCode0() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // OSC 0 ; title BEL
        parser.feed(Array("\u{1B}]0;My Title\u{07}".utf8))
        #expect(actions == [.setWindowTitle("My Title")])
    }

    @Test func oscWindowTitleCode2() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // OSC 2 ; title BEL
        parser.feed(Array("\u{1B}]2;Window Title\u{07}".utf8))
        #expect(actions == [.setWindowTitle("Window Title")])
    }

    @Test func oscWindowTitleWithST() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // OSC 0 ; title ESC \ (ST = String Terminator)
        parser.feed(Array("\u{1B}]0;Title\u{1B}\\".utf8))
        #expect(actions == [.setWindowTitle("Title")])
    }

    // MARK: - Mixed sequences

    @Test func interleavedTextAndEscapes() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        // "AB" then cursor up 1 then "C"
        parser.feed(Array("AB\u{1B}[AC".utf8))
        #expect(actions == [
            .print("A"),
            .print("B"),
            .cursorUp(1),
            .print("C"),
        ])
    }

    @Test func textWithCRLF() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("Hi\r\n".utf8))
        #expect(actions == [.print("H"), .print("i"), .carriageReturn, .lineFeed])
    }

    @Test func sgrThenText() {
        var actions: [VTAction] = []
        let parser = VTParser { action in actions.append(action) }
        parser.feed(Array("\u{1B}[31mRed\u{1B}[0m".utf8))
        #expect(actions == [
            .sgr([31]),
            .print("R"),
            .print("e"),
            .print("d"),
            .sgr([0]),
        ])
    }
}
