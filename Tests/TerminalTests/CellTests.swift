import Testing
@testable import Terminal

struct CellTests {
    @Test func defaultCell() {
        let cell = Cell()
        #expect(cell.character == " ")
        #expect(cell.fg == .default)
        #expect(cell.bg == .default)
        #expect(cell.attributes.isEmpty)
        #expect(cell.width == 1)
    }

    @Test func cellAttributesOptionSet() {
        var attrs: CellAttributes = [.bold, .italic]
        #expect(attrs.contains(.bold))
        #expect(attrs.contains(.italic))
        #expect(!attrs.contains(.underline))
        attrs.insert(.underline)
        #expect(attrs.contains(.underline))
    }

    @Test func terminalColorEquality() {
        #expect(TerminalColor.indexed(1) == TerminalColor.indexed(1))
        #expect(TerminalColor.indexed(1) != TerminalColor.indexed(2))
        #expect(TerminalColor.rgb(255, 0, 0) == TerminalColor.rgb(255, 0, 0))
        #expect(TerminalColor.default != TerminalColor.indexed(0))
    }

    @Test func cellReset() {
        var cell = Cell()
        cell.character = "A"
        cell.fg = .indexed(1)
        cell.attributes = [.bold, .underline]
        cell.reset()
        #expect(cell.character == " ")
        #expect(cell.fg == .default)
        #expect(cell.attributes.isEmpty)
    }
}
