# Lume P1 — Minimal Functional Terminal — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS terminal emulator that can fork a shell, parse VT escape sequences, render a text grid, and handle keyboard input with scrollback.

**Architecture:** SPM project with 4 targets — `CTerminal` (C bridge for forkpty), `Terminal` (pure Swift: PTY, VTParser, TerminalState), `TerminalUI` (NSView + CoreText rendering), `Lume` (SwiftUI app). Data flows: PTY stdout → VTParser → VTAction → TerminalState → TerminalNSView redraw; Keyboard → TerminalNSView → bytes → PTY stdin.

**Tech Stack:** Swift 5.9+, SPM, AppKit (NSView), CoreText, SwiftUI (app shell), Darwin/POSIX (forkpty, ioctl), macOS 14+ Sonoma

---

## File Structure

```
Lume/
├── Package.swift
├── Sources/
│   ├── CTerminal/
│   │   ├── include/CTerminal.h      # Expose forkpty/openpty via <util.h>
│   │   └── CTerminal.c              # Empty (header-only bridge)
│   ├── Terminal/
│   │   ├── Cell.swift               # Cell struct + CellAttributes + TerminalColor
│   │   ├── VTAction.swift           # enum VTAction (all parser output actions)
│   │   ├── VTParser.swift           # State machine (ground, escape, csi, osc, utf8)
│   │   ├── TerminalState.swift      # Grid of cells, cursor, scrollback, modes
│   │   ├── PTY.swift                # forkpty wrapper, DispatchIO read, resize
│   │   └── TerminalSession.swift    # Orchestrator: PTY + Parser + State + throttle
│   ├── TerminalUI/
│   │   ├── TerminalNSView.swift     # NSView: CoreText render, keyDown, mouse selection
│   │   └── TerminalView.swift       # NSViewRepresentable wrapper
│   └── Lume/
│       ├── LumeApp.swift            # @main SwiftUI entry
│       └── MainWindow.swift         # Single window containing TerminalView
├── Tests/
│   └── TerminalTests/
│       ├── VTParserTests.swift
│       └── TerminalStateTests.swift
└── Resources/                        # Empty in P1
```

---

## Task 1: SPM Project Skeleton + CTerminal Bridge

**Files:**
- Create: `Package.swift`
- Create: `Sources/CTerminal/include/CTerminal.h`
- Create: `Sources/CTerminal/CTerminal.c`
- Create: `Sources/Terminal/Cell.swift` (placeholder)
- Create: `Sources/Lume/LumeApp.swift` (placeholder)

- [ ] **Step 1: Create `Package.swift`**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Lume",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CTerminal",
            path: "Sources/CTerminal",
            publicHeadersPath: "include"
        ),
        .target(
            name: "Terminal",
            dependencies: ["CTerminal"],
            path: "Sources/Terminal"
        ),
        .target(
            name: "TerminalUI",
            dependencies: ["Terminal"],
            path: "Sources/TerminalUI"
        ),
        .executableTarget(
            name: "Lume",
            dependencies: ["TerminalUI"],
            path: "Sources/Lume"
        ),
        .testTarget(
            name: "TerminalTests",
            dependencies: ["Terminal"],
            path: "Tests/TerminalTests"
        ),
    ]
)
```

- [ ] **Step 2: Create `CTerminal.h`**

```c
#ifndef CTerminal_h
#define CTerminal_h

#include <util.h>

#endif
```

- [ ] **Step 3: Create `CTerminal.c`**

```c
// Empty — header-only bridge for forkpty/openpty
```

- [ ] **Step 4: Create placeholder files so SPM resolves**

`Sources/Terminal/Cell.swift`:
```swift
import Foundation

public struct Cell {
    public var character: Character = " "
}
```

`Sources/TerminalUI/TerminalView.swift`:
```swift
import SwiftUI

public struct TerminalView: View {
    public init() {}
    public var body: some View {
        Text("Terminal placeholder")
    }
}
```

`Sources/Lume/LumeApp.swift`:
```swift
import SwiftUI
import TerminalUI

@main
struct LumeApp: App {
    var body: some Scene {
        WindowGroup {
            TerminalView()
        }
    }
}
```

- [ ] **Step 5: Verify build**

Run: `cd /Users/louis/claude-local/lume && swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 6: Verify CTerminal bridge works**

Add a temporary test in `Tests/TerminalTests/VTParserTests.swift`:
```swift
import XCTest
import CTerminal

final class VTParserTests: XCTestCase {
    func testCTerminalBridgeImport() {
        // forkpty is available if CTerminal.h is correct
        // Just verify the import compiles
        XCTAssertTrue(true)
    }
}
```

Run: `swift test 2>&1`
Expected: Test suite passes

- [ ] **Step 7: Commit**

```bash
git add Package.swift Sources/ Tests/
git commit -m "feat: SPM project skeleton with CTerminal forkpty bridge"
```

---

## Task 2: Cell, CellAttributes, TerminalColor

**Files:**
- Create: `Sources/Terminal/Cell.swift` (replace placeholder)

- [ ] **Step 1: Write the test**

Create `Tests/TerminalTests/CellTests.swift`:
```swift
import XCTest
@testable import Terminal

final class CellTests: XCTestCase {
    func testDefaultCell() {
        let cell = Cell()
        XCTAssertEqual(cell.character, " ")
        XCTAssertEqual(cell.fg, .default)
        XCTAssertEqual(cell.bg, .default)
        XCTAssertTrue(cell.attributes.isEmpty)
        XCTAssertEqual(cell.width, 1)
    }

    func testCellAttributesOptionSet() {
        var attrs: CellAttributes = [.bold, .italic]
        XCTAssertTrue(attrs.contains(.bold))
        XCTAssertTrue(attrs.contains(.italic))
        XCTAssertFalse(attrs.contains(.underline))
        attrs.insert(.underline)
        XCTAssertTrue(attrs.contains(.underline))
    }

    func testTerminalColorEquality() {
        XCTAssertEqual(TerminalColor.indexed(1), TerminalColor.indexed(1))
        XCTAssertNotEqual(TerminalColor.indexed(1), TerminalColor.indexed(2))
        XCTAssertEqual(TerminalColor.rgb(255, 0, 0), TerminalColor.rgb(255, 0, 0))
        XCTAssertNotEqual(TerminalColor.default, TerminalColor.indexed(0))
    }

    func testCellReset() {
        var cell = Cell()
        cell.character = "A"
        cell.fg = .indexed(1)
        cell.attributes = [.bold, .underline]
        cell.reset()
        XCTAssertEqual(cell.character, " ")
        XCTAssertEqual(cell.fg, .default)
        XCTAssertTrue(cell.attributes.isEmpty)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter CellTests 2>&1`
Expected: FAIL — `Cell` doesn't have the full API yet

- [ ] **Step 3: Implement Cell, CellAttributes, TerminalColor**

Replace `Sources/Terminal/Cell.swift`:
```swift
public enum TerminalColor: Equatable, Sendable {
    case `default`
    case indexed(UInt8)       // 0-255
    case rgb(UInt8, UInt8, UInt8)
}

public struct CellAttributes: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let bold      = CellAttributes(rawValue: 1 << 0)
    public static let dim       = CellAttributes(rawValue: 1 << 1)
    public static let italic    = CellAttributes(rawValue: 1 << 2)
    public static let underline = CellAttributes(rawValue: 1 << 3)
    public static let inverse   = CellAttributes(rawValue: 1 << 4)
}

public struct Cell: Sendable {
    public var character: Character = " "
    public var fg: TerminalColor = .default
    public var bg: TerminalColor = .default
    public var attributes: CellAttributes = []
    public var width: UInt8 = 1

    public init() {}

    public mutating func reset() {
        character = " "
        fg = .default
        bg = .default
        attributes = []
        width = 1
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter CellTests 2>&1`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/Terminal/Cell.swift Tests/TerminalTests/CellTests.swift
git commit -m "feat: Cell, CellAttributes, TerminalColor types"
```

---

## Task 3: VTAction Enum

**Files:**
- Create: `Sources/Terminal/VTAction.swift`

- [ ] **Step 1: Create VTAction**

```swift
public enum VTAction: Equatable, Sendable {
    // Printable character
    case print(Character)

    // C0 controls
    case carriageReturn          // CR \r
    case lineFeed                // LF \n
    case backspace               // BS \x08
    case tab                     // HT \x09
    case bell                    // BEL \x07

    // Cursor movement (CSI)
    case cursorUp(Int)           // CUU  ESC[A
    case cursorDown(Int)         // CUD  ESC[B
    case cursorForward(Int)      // CUF  ESC[C
    case cursorBackward(Int)     // CUB  ESC[D
    case cursorPosition(row: Int, col: Int)  // CUP  ESC[H
    case cursorCharAbsolute(Int) // CHA  ESC[G
    case cursorLineAbsolute(Int) // VPA  ESC[d

    // Erase
    case eraseInDisplay(Int)     // ED   ESC[J  (0=below, 1=above, 2=all)
    case eraseInLine(Int)        // EL   ESC[K  (0=right, 1=left, 2=all)

    // SGR (Select Graphic Rendition)
    case sgr([Int])              // ESC[...m  — raw parameter list

    // Scroll
    case scrollUp(Int)           // SU   ESC[S
    case scrollDown(Int)         // SD   ESC[T
    case setScrollRegion(top: Int, bottom: Int)  // DECSTBM  ESC[r

    // Modes
    case setMode(Int, Bool)      // DECSET/DECRST ESC[?Nh / ESC[?Nl

    // OSC (Operating System Command)
    case setWindowTitle(String)  // OSC 0/1/2

    // Index / reverse index
    case index                   // IND  ESC D
    case reverseIndex            // RI   ESC M

    // Designate character set (ignore in P1 but parse to avoid garbled output)
    case designateCharset

    // Save/restore cursor
    case saveCursor              // DECSC  ESC 7
    case restoreCursor           // DECRC  ESC 8
}
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/Terminal/VTAction.swift
git commit -m "feat: VTAction enum covering all P1 escape sequences"
```

---

## Task 4: VTParser — State Machine

**Files:**
- Create: `Sources/Terminal/VTParser.swift`
- Create: `Tests/TerminalTests/VTParserTests.swift` (replace placeholder)

This is the largest task. The parser is a state machine based on Paul Flo Williams' model (vt100.net). It consumes bytes and emits `VTAction` values.

### Sub-task 4a: Parser skeleton + ground state (printable chars, C0 controls)

- [ ] **Step 1: Write tests for ground state**

Replace `Tests/TerminalTests/VTParserTests.swift`:
```swift
import XCTest
@testable import Terminal

final class VTParserTests: XCTestCase {
    var actions: [VTAction] = []
    var parser: VTParser!

    override func setUp() {
        actions = []
        parser = VTParser { [self] action in
            actions.append(action)
        }
    }

    // MARK: - Ground state (printable + C0)

    func testPrintableASCII() {
        parser.feed(Array("Hello".utf8))
        XCTAssertEqual(actions, [
            .print("H"), .print("e"), .print("l"), .print("l"), .print("o")
        ])
    }

    func testControlCharacters() {
        parser.feed([0x0D])  // CR
        parser.feed([0x0A])  // LF
        parser.feed([0x08])  // BS
        parser.feed([0x09])  // HT
        parser.feed([0x07])  // BEL
        XCTAssertEqual(actions, [
            .carriageReturn, .lineFeed, .backspace, .tab, .bell
        ])
    }

    func testUTF8MultibyteCharacter() {
        // é is 0xC3 0xA9
        parser.feed(Array("é".utf8))
        XCTAssertEqual(actions, [.print("é")])
    }

    func testUTF8Emoji() {
        parser.feed(Array("🚀".utf8))
        XCTAssertEqual(actions, [.print("🚀")])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter VTParserTests 2>&1`
Expected: FAIL — VTParser doesn't exist yet

- [ ] **Step 3: Implement parser skeleton**

Create `Sources/Terminal/VTParser.swift`:
```swift
public final class VTParser: Sendable {
    public typealias ActionHandler = @Sendable (VTAction) -> Void

    private enum State {
        case ground
        case escape
        case escapeIntermediate
        case csiEntry
        case csiParam
        case csiIntermediate
        case oscString
        case utf8
    }

    private let handler: ActionHandler
    private var state: State = .ground

    // CSI accumulation
    private var csiParams: [Int] = []
    private var currentParam: Int = 0
    private var hasCurrentParam: Bool = false
    private var csiPrivateMarker: Character? = nil
    private var csiIntermediate: UInt8 = 0

    // OSC accumulation
    private var oscPayload: [UInt8] = []

    // UTF-8 accumulation
    private var utf8Buffer: [UInt8] = []
    private var utf8Remaining: Int = 0

    public init(handler: @escaping ActionHandler) {
        self.handler = handler
    }

    public func feed(_ bytes: [UInt8]) {
        for byte in bytes {
            processByte(byte)
        }
    }

    private func emit(_ action: VTAction) {
        handler(action)
    }

    private func processByte(_ byte: UInt8) {
        switch state {
        case .ground:
            processGround(byte)
        case .escape:
            processEscape(byte)
        case .escapeIntermediate:
            processEscapeIntermediate(byte)
        case .csiEntry:
            processCSIEntry(byte)
        case .csiParam:
            processCSIParam(byte)
        case .csiIntermediate:
            processCSIIntermediate(byte)
        case .oscString:
            processOSC(byte)
        case .utf8:
            processUTF8(byte)
        }
    }

    // MARK: - Ground

    private func processGround(_ byte: UInt8) {
        switch byte {
        case 0x1B:
            state = .escape
        case 0x00...0x06, 0x0E...0x1A, 0x1C...0x1F:
            // Ignored C0 controls in P1
            break
        case 0x07:
            emit(.bell)
        case 0x08:
            emit(.backspace)
        case 0x09:
            emit(.tab)
        case 0x0A, 0x0B, 0x0C:
            emit(.lineFeed)
        case 0x0D:
            emit(.carriageReturn)
        case 0x20...0x7E:
            emit(.print(Character(UnicodeScalar(byte))))
        case 0x7F:
            break // DEL — ignore
        case 0xC0...0xDF:
            utf8Buffer = [byte]
            utf8Remaining = 1
            state = .utf8
        case 0xE0...0xEF:
            utf8Buffer = [byte]
            utf8Remaining = 2
            state = .utf8
        case 0xF0...0xF7:
            utf8Buffer = [byte]
            utf8Remaining = 3
            state = .utf8
        default:
            break // Invalid leading byte, ignore
        }
    }

    // MARK: - UTF-8

    private func processUTF8(_ byte: UInt8) {
        guard byte & 0xC0 == 0x80 else {
            // Invalid continuation — drop buffer, reprocess byte in ground
            utf8Buffer = []
            utf8Remaining = 0
            state = .ground
            processByte(byte)
            return
        }
        utf8Buffer.append(byte)
        utf8Remaining -= 1
        if utf8Remaining == 0 {
            state = .ground
            if let str = String(bytes: utf8Buffer, encoding: .utf8),
               let char = str.first {
                emit(.print(char))
            }
            utf8Buffer = []
        }
    }

    // MARK: - Escape

    private func processEscape(_ byte: UInt8) {
        switch byte {
        case 0x5B: // [  → CSI
            state = .csiEntry
            csiParams = []
            currentParam = 0
            hasCurrentParam = false
            csiPrivateMarker = nil
            csiIntermediate = 0
        case 0x5D: // ]  → OSC
            state = .oscString
            oscPayload = []
        case 0x44: // D  → Index
            emit(.index)
            state = .ground
        case 0x4D: // M  → Reverse Index
            emit(.reverseIndex)
            state = .ground
        case 0x37: // 7  → Save Cursor
            emit(.saveCursor)
            state = .ground
        case 0x38: // 8  → Restore Cursor
            emit(.restoreCursor)
            state = .ground
        case 0x28, 0x29, 0x2A, 0x2B: // ( ) * + → Designate charset
            state = .escapeIntermediate
        default:
            state = .ground
        }
    }

    private func processEscapeIntermediate(_ byte: UInt8) {
        // Consume one byte after charset designator and go back to ground
        emit(.designateCharset)
        state = .ground
    }

    // MARK: - CSI

    private func processCSIEntry(_ byte: UInt8) {
        switch byte {
        case 0x3F: // ? → private mode marker
            csiPrivateMarker = "?"
            state = .csiParam
        case 0x30...0x39: // digit
            currentParam = Int(byte - 0x30)
            hasCurrentParam = true
            state = .csiParam
        case 0x3B: // ; → separator with empty first param
            csiParams.append(0)
            state = .csiParam
        case 0x20: // space → intermediate
            csiIntermediate = byte
            state = .csiIntermediate
        case 0x40...0x7E: // final byte
            dispatchCSI(byte)
            state = .ground
        default:
            state = .ground
        }
    }

    private func processCSIParam(_ byte: UInt8) {
        switch byte {
        case 0x30...0x39:
            currentParam = currentParam * 10 + Int(byte - 0x30)
            hasCurrentParam = true
        case 0x3B:
            csiParams.append(hasCurrentParam ? currentParam : 0)
            currentParam = 0
            hasCurrentParam = false
        case 0x20: // space → intermediate
            if hasCurrentParam { csiParams.append(currentParam) }
            csiIntermediate = byte
            state = .csiIntermediate
        case 0x40...0x7E:
            if hasCurrentParam { csiParams.append(currentParam) }
            dispatchCSI(byte)
            state = .ground
        default:
            state = .ground
        }
    }

    private func processCSIIntermediate(_ byte: UInt8) {
        switch byte {
        case 0x20...0x2F:
            csiIntermediate = byte
        case 0x40...0x7E:
            dispatchCSI(byte)
            state = .ground
        default:
            state = .ground
        }
    }

    private func dispatchCSI(_ finalByte: UInt8) {
        let p = csiParams
        let first = p.first ?? 0

        if csiPrivateMarker == "?" {
            // DECSET / DECRST
            let mode = first
            switch finalByte {
            case 0x68: // h → set
                emit(.setMode(mode, true))
            case 0x6C: // l → reset
                emit(.setMode(mode, false))
            default:
                break
            }
            return
        }

        switch finalByte {
        case 0x41: // A → CUU
            emit(.cursorUp(max(first, 1)))
        case 0x42: // B → CUD
            emit(.cursorDown(max(first, 1)))
        case 0x43: // C → CUF
            emit(.cursorForward(max(first, 1)))
        case 0x44: // D → CUB
            emit(.cursorBackward(max(first, 1)))
        case 0x47: // G → CHA
            emit(.cursorCharAbsolute(max(first, 1)))
        case 0x48, 0x66: // H, f → CUP
            let row = max(p.count > 0 ? (p[0] == 0 ? 1 : p[0]) : 1, 1)
            let col = max(p.count > 1 ? (p[1] == 0 ? 1 : p[1]) : 1, 1)
            emit(.cursorPosition(row: row, col: col))
        case 0x4A: // J → ED
            emit(.eraseInDisplay(first))
        case 0x4B: // K → EL
            emit(.eraseInLine(first))
        case 0x53: // S → SU
            emit(.scrollUp(max(first, 1)))
        case 0x54: // T → SD
            emit(.scrollDown(max(first, 1)))
        case 0x64: // d → VPA
            emit(.cursorLineAbsolute(max(first, 1)))
        case 0x6D: // m → SGR
            emit(.sgr(p.isEmpty ? [0] : p))
        case 0x72: // r → DECSTBM
            let top = max(p.count > 0 ? p[0] : 1, 1)
            let bottom = p.count > 1 ? p[1] : 0  // 0 means "last line"
            emit(.setScrollRegion(top: top, bottom: bottom))
        default:
            break // Unknown CSI — ignore
        }
    }

    // MARK: - OSC

    private func processOSC(_ byte: UInt8) {
        switch byte {
        case 0x07: // BEL — OSC terminator
            finishOSC()
            state = .ground
        case 0x1B: // ESC — might be ST (ESC \)
            // Simplified: treat ESC as OSC terminator too
            finishOSC()
            state = .ground
        default:
            oscPayload.append(byte)
        }
    }

    private func finishOSC() {
        guard let str = String(bytes: oscPayload, encoding: .utf8) else { return }
        // Format: "N;title" where N is 0, 1, or 2
        guard let semicolonIdx = str.firstIndex(of: ";") else { return }
        let codeStr = str[str.startIndex..<semicolonIdx]
        let title = String(str[str.index(after: semicolonIdx)...])
        if let code = Int(codeStr), (0...2).contains(code) {
            emit(.setWindowTitle(title))
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter VTParserTests 2>&1`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/Terminal/VTParser.swift Sources/Terminal/VTAction.swift Tests/TerminalTests/VTParserTests.swift
git commit -m "feat: VTParser state machine with ground state + UTF-8"
```

### Sub-task 4b: CSI sequence tests

- [ ] **Step 6: Write CSI tests**

Append to `VTParserTests.swift`:
```swift
// MARK: - CSI sequences

func testCursorMovement() {
    parser.feed(Array("\u{1B}[5A".utf8))   // CUU 5
    parser.feed(Array("\u{1B}[3B".utf8))   // CUD 3
    parser.feed(Array("\u{1B}[2C".utf8))   // CUF 2
    parser.feed(Array("\u{1B}[D".utf8))    // CUB 1 (default)
    XCTAssertEqual(actions, [
        .cursorUp(5), .cursorDown(3), .cursorForward(2), .cursorBackward(1)
    ])
}

func testCursorPosition() {
    parser.feed(Array("\u{1B}[10;20H".utf8))
    XCTAssertEqual(actions, [.cursorPosition(row: 10, col: 20)])
}

func testCursorPositionDefaults() {
    parser.feed(Array("\u{1B}[H".utf8))  // No params → (1,1)
    XCTAssertEqual(actions, [.cursorPosition(row: 1, col: 1)])
}

func testEraseInDisplay() {
    parser.feed(Array("\u{1B}[2J".utf8))
    XCTAssertEqual(actions, [.eraseInDisplay(2)])
}

func testEraseInLine() {
    parser.feed(Array("\u{1B}[K".utf8))  // default = 0
    XCTAssertEqual(actions, [.eraseInLine(0)])
}

func testSGR() {
    parser.feed(Array("\u{1B}[1;31m".utf8))  // bold + red
    XCTAssertEqual(actions, [.sgr([1, 31])])
}

func testSGRReset() {
    parser.feed(Array("\u{1B}[m".utf8))  // no param → reset (0)
    XCTAssertEqual(actions, [.sgr([0])])
}

func testScrollRegion() {
    parser.feed(Array("\u{1B}[5;20r".utf8))
    XCTAssertEqual(actions, [.setScrollRegion(top: 5, bottom: 20)])
}

func testDECSET() {
    parser.feed(Array("\u{1B}[?1049h".utf8))  // alternate screen on
    XCTAssertEqual(actions, [.setMode(1049, true)])
}

func testDECRST() {
    parser.feed(Array("\u{1B}[?25l".utf8))  // cursor invisible
    XCTAssertEqual(actions, [.setMode(25, false)])
}

func testScrollUpDown() {
    parser.feed(Array("\u{1B}[3S".utf8))  // scroll up 3
    parser.feed(Array("\u{1B}[T".utf8))   // scroll down 1
    XCTAssertEqual(actions, [.scrollUp(3), .scrollDown(1)])
}

func testCHA() {
    parser.feed(Array("\u{1B}[10G".utf8))
    XCTAssertEqual(actions, [.cursorCharAbsolute(10)])
}

func testVPA() {
    parser.feed(Array("\u{1B}[5d".utf8))
    XCTAssertEqual(actions, [.cursorLineAbsolute(5)])
}
```

- [ ] **Step 7: Run CSI tests**

Run: `swift test --filter VTParserTests 2>&1`
Expected: All tests PASS

- [ ] **Step 8: Commit**

```bash
git add Tests/TerminalTests/VTParserTests.swift
git commit -m "test: comprehensive CSI sequence tests for VTParser"
```

### Sub-task 4c: Escape + OSC tests

- [ ] **Step 9: Write escape and OSC tests**

Append to `VTParserTests.swift`:
```swift
// MARK: - Escape sequences

func testIndex() {
    parser.feed([0x1B, 0x44])  // ESC D
    XCTAssertEqual(actions, [.index])
}

func testReverseIndex() {
    parser.feed([0x1B, 0x4D])  // ESC M
    XCTAssertEqual(actions, [.reverseIndex])
}

func testSaveRestoreCursor() {
    parser.feed([0x1B, 0x37])  // ESC 7
    parser.feed([0x1B, 0x38])  // ESC 8
    XCTAssertEqual(actions, [.saveCursor, .restoreCursor])
}

// MARK: - OSC

func testOSCWindowTitle() {
    // ESC ] 0 ; My Title BEL
    var bytes: [UInt8] = [0x1B, 0x5D]
    bytes.append(contentsOf: Array("0;My Title".utf8))
    bytes.append(0x07)
    parser.feed(bytes)
    XCTAssertEqual(actions, [.setWindowTitle("My Title")])
}

func testOSCTitleCode2() {
    var bytes: [UInt8] = [0x1B, 0x5D]
    bytes.append(contentsOf: Array("2;Window Title".utf8))
    bytes.append(0x07)
    parser.feed(bytes)
    XCTAssertEqual(actions, [.setWindowTitle("Window Title")])
}

// MARK: - Mixed sequences

func testMixedOutput() {
    // Print "Hi", then cursor move, then more text
    var bytes: [UInt8] = Array("Hi".utf8)
    bytes.append(contentsOf: Array("\u{1B}[2;1H".utf8))
    bytes.append(contentsOf: Array("ok".utf8))
    parser.feed(bytes)
    XCTAssertEqual(actions, [
        .print("H"), .print("i"),
        .cursorPosition(row: 2, col: 1),
        .print("o"), .print("k")
    ])
}
```

- [ ] **Step 10: Run all parser tests**

Run: `swift test --filter VTParserTests 2>&1`
Expected: All tests PASS

- [ ] **Step 11: Commit**

```bash
git add Tests/TerminalTests/VTParserTests.swift
git commit -m "test: escape, OSC, and mixed sequence tests for VTParser"
```

---

## Task 5: TerminalState — Grid, Cursor, Writing

**Files:**
- Create: `Sources/Terminal/TerminalState.swift`
- Create: `Tests/TerminalTests/TerminalStateTests.swift`

### Sub-task 5a: Basic grid + cursor + print

- [ ] **Step 1: Write tests for basic grid operations**

Create `Tests/TerminalTests/TerminalStateTests.swift`:
```swift
import XCTest
@testable import Terminal

final class TerminalStateTests: XCTestCase {
    func testInitialState() {
        let state = TerminalState(columns: 80, rows: 24) // class — `let` is fine
        XCTAssertEqual(state.columns, 80)
        XCTAssertEqual(state.rows, 24)
        XCTAssertEqual(state.cursorX, 0)
        XCTAssertEqual(state.cursorY, 0)
        XCTAssertTrue(state.cursorVisible)
    }

    func testPrintCharacter() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        XCTAssertEqual(state.cellAt(row: 0, col: 0).character, "A")
        XCTAssertEqual(state.cursorX, 1)
    }

    func testPrintWrapsAtEndOfLine() {
        let state = TerminalState(columns: 5, rows: 3)
        for char in "Hello!" {
            state.apply(.print(char))
        }
        // "Hello" on row 0, "!" wraps to row 1
        XCTAssertEqual(state.cellAt(row: 0, col: 4).character, "o")
        XCTAssertEqual(state.cellAt(row: 1, col: 0).character, "!")
        XCTAssertEqual(state.cursorX, 1)
        XCTAssertEqual(state.cursorY, 1)
    }

    func testCarriageReturn() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.carriageReturn)
        XCTAssertEqual(state.cursorX, 0)
        XCTAssertEqual(state.cursorY, 0)
    }

    func testLineFeed() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.lineFeed)
        XCTAssertEqual(state.cursorY, 1)
    }

    func testBackspace() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))
        state.apply(.print("B"))
        state.apply(.backspace)
        XCTAssertEqual(state.cursorX, 1)
    }

    func testBackspaceAtColumn0() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.backspace)
        XCTAssertEqual(state.cursorX, 0) // Stays at 0
    }

    func testTab() {
        let state = TerminalState(columns: 80, rows: 24)
        state.apply(.print("A"))  // col 1
        state.apply(.tab)
        XCTAssertEqual(state.cursorX, 8) // Next tab stop
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter TerminalStateTests 2>&1`
Expected: FAIL — TerminalState doesn't exist yet

- [ ] **Step 3: Implement TerminalState basics**

Create `Sources/Terminal/TerminalState.swift`:
```swift
public final class TerminalState {
    public private(set) var columns: Int
    public private(set) var rows: Int
    public private(set) var cursorX: Int = 0
    public private(set) var cursorY: Int = 0
    public var cursorVisible: Bool = true
    public private(set) var windowTitle: String = "Lume"

    // Thread safety: lock protects all mutable state.
    // ioQueue writes via apply(), main thread reads for rendering.
    private let lock = NSLock()

    // Active screen grid
    private var grid: [[Cell]]

    // Scrollback buffer
    private var scrollback: [[Cell]] = []
    public let maxScrollback: Int = 10_000

    // Scroll region (1-based in VT, stored 0-based)
    private var scrollTop: Int = 0
    private var scrollBottom: Int

    // Alternate screen
    private var alternateGrid: [[Cell]]?
    private var savedMainCursorX: Int = 0
    private var savedMainCursorY: Int = 0
    public private(set) var isAlternateScreen: Bool = false

    // Saved cursor (DECSC/DECRC)
    private var savedCursorX: Int = 0
    private var savedCursorY: Int = 0

    // Current pen (attributes for new characters)
    private var pen: Cell = Cell()

    // Modes
    public private(set) var bracketedPasteMode: Bool = false

    // Dirty tracking
    public private(set) var dirtyLines: Set<Int> = []

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
        self.scrollBottom = rows - 1
        self.grid = Self.makeGrid(columns: columns, rows: rows)
    }

    private static func makeGrid(columns: Int, rows: Int) -> [[Cell]] {
        Array(repeating: Array(repeating: Cell(), count: columns), count: rows)
    }

    public func cellAt(row: Int, col: Int) -> Cell {
        lock.lock()
        defer { lock.unlock() }
        guard row >= 0, row < rows, col >= 0, col < columns else { return Cell() }
        return grid[row][col]
    }

    public func clearDirty() {
        lock.lock()
        defer { lock.unlock() }
        dirtyLines.removeAll()
    }

    // MARK: - Apply actions (called from ioQueue — lock protects state)

    public func apply(_ action: VTAction) {
        lock.lock()
        defer { lock.unlock() }
        switch action {
        case .print(let char):
            printChar(char)
        case .carriageReturn:
            cursorX = 0
        case .lineFeed:
            lineFeed()
        case .backspace:
            if cursorX > 0 { cursorX -= 1 }
        case .tab:
            cursorX = min(((cursorX / 8) + 1) * 8, columns - 1)
        case .bell:
            break // No-op in P1
        case .cursorUp(let n):
            cursorY = max(cursorY - n, 0)
        case .cursorDown(let n):
            cursorY = min(cursorY + n, rows - 1)
        case .cursorForward(let n):
            cursorX = min(cursorX + n, columns - 1)
        case .cursorBackward(let n):
            cursorX = max(cursorX - n, 0)
        case .cursorPosition(let row, let col):
            cursorY = min(max(row - 1, 0), rows - 1)
            cursorX = min(max(col - 1, 0), columns - 1)
        case .cursorCharAbsolute(let col):
            cursorX = min(max(col - 1, 0), columns - 1)
        case .cursorLineAbsolute(let row):
            cursorY = min(max(row - 1, 0), rows - 1)
        case .eraseInDisplay(let mode):
            eraseInDisplay(mode)
        case .eraseInLine(let mode):
            eraseInLine(mode)
        case .sgr(let params):
            applySGR(params)
        case .scrollUp(let n):
            for _ in 0..<n { scrollRegionUp() }
        case .scrollDown(let n):
            for _ in 0..<n { scrollRegionDown() }
        case .setScrollRegion(let top, let bottom):
            scrollTop = max(top - 1, 0)
            scrollBottom = (bottom == 0) ? rows - 1 : min(bottom - 1, rows - 1)
            cursorX = 0
            cursorY = 0
        case .setMode(let mode, let value):
            applyMode(mode, value)
        case .setWindowTitle(let title):
            windowTitle = title
        case .index:
            indexDown()
        case .reverseIndex:
            reverseIndexUp()
        case .saveCursor:
            savedCursorX = cursorX
            savedCursorY = cursorY
        case .restoreCursor:
            cursorX = savedCursorX
            cursorY = savedCursorY
        case .designateCharset:
            break // Ignored in P1
        }
    }

    // MARK: - Print

    private func printChar(_ char: Character) {
        if cursorX >= columns {
            cursorX = 0
            lineFeed()
        }
        var cell = pen
        cell.character = char
        grid[cursorY][cursorX] = cell
        dirtyLines.insert(cursorY)
        cursorX += 1
    }

    // MARK: - Line feed / scroll

    private func lineFeed() {
        if cursorY == scrollBottom {
            scrollRegionUp()
        } else if cursorY < rows - 1 {
            cursorY += 1
        }
    }

    private func indexDown() {
        lineFeed()
    }

    private func reverseIndexUp() {
        if cursorY == scrollTop {
            scrollRegionDown()
        } else if cursorY > 0 {
            cursorY -= 1
        }
    }

    private func scrollRegionUp() {
        let line = grid[scrollTop]
        if !isAlternateScreen && scrollTop == 0 {
            scrollback.append(line)
            if scrollback.count > maxScrollback {
                scrollback.removeFirst()
            }
        }
        grid.remove(at: scrollTop)
        grid.insert(Array(repeating: Cell(), count: columns), at: scrollBottom)
        for row in scrollTop...scrollBottom {
            dirtyLines.insert(row)
        }
    }

    private func scrollRegionDown() {
        grid.remove(at: scrollBottom)
        grid.insert(Array(repeating: Cell(), count: columns), at: scrollTop)
        for row in scrollTop...scrollBottom {
            dirtyLines.insert(row)
        }
    }

    // MARK: - Erase

    private func eraseInDisplay(_ mode: Int) {
        switch mode {
        case 0: // Below
            eraseInLine(0)
            for row in (cursorY + 1)..<rows {
                eraseLine(row)
            }
        case 1: // Above
            eraseInLine(1)
            for row in 0..<cursorY {
                eraseLine(row)
            }
        case 2: // All
            for row in 0..<rows {
                eraseLine(row)
            }
        default:
            break
        }
    }

    private func eraseInLine(_ mode: Int) {
        switch mode {
        case 0: // Right
            for col in cursorX..<columns {
                grid[cursorY][col] = Cell()
            }
        case 1: // Left
            for col in 0...min(cursorX, columns - 1) {
                grid[cursorY][col] = Cell()
            }
        case 2: // All
            eraseLine(cursorY)
        default:
            break
        }
        dirtyLines.insert(cursorY)
    }

    private func eraseLine(_ row: Int) {
        guard row >= 0, row < rows else { return }
        grid[row] = Array(repeating: Cell(), count: columns)
        dirtyLines.insert(row)
    }

    // MARK: - SGR

    private func applySGR(_ params: [Int]) {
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
                if let (color, advance) = parseExtendedColor(params, from: i + 1) {
                    pen.fg = color
                    i += advance
                }
            case 39:
                pen.fg = .default
            case 40...47:
                pen.bg = .indexed(UInt8(p - 40))
            case 48:
                if let (color, advance) = parseExtendedColor(params, from: i + 1) {
                    pen.bg = color
                    i += advance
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

    private func parseExtendedColor(_ params: [Int], from index: Int) -> (TerminalColor, Int)? {
        guard index < params.count else { return nil }
        if params[index] == 5, index + 1 < params.count {
            // 256 color: 38;5;N
            return (.indexed(UInt8(clamping: params[index + 1])), 2)
        } else if params[index] == 2, index + 3 < params.count {
            // True color: 38;2;R;G;B
            let r = UInt8(clamping: params[index + 1])
            let g = UInt8(clamping: params[index + 2])
            let b = UInt8(clamping: params[index + 3])
            return (.rgb(r, g, b), 4)
        }
        return nil
    }

    // MARK: - Modes

    private func applyMode(_ mode: Int, _ value: Bool) {
        switch mode {
        case 25:
            cursorVisible = value
        case 1049:
            if value {
                savedMainCursorX = cursorX
                savedMainCursorY = cursorY
                alternateGrid = grid
                grid = Self.makeGrid(columns: columns, rows: rows)
                isAlternateScreen = true
                cursorX = 0
                cursorY = 0
            } else {
                if let alt = alternateGrid {
                    grid = alt
                    alternateGrid = nil
                }
                isAlternateScreen = false
                cursorX = savedMainCursorX
                cursorY = savedMainCursorY
            }
            for row in 0..<rows { dirtyLines.insert(row) }
        case 2004:
            bracketedPasteMode = value
        default:
            break
        }
    }

    // MARK: - Resize (internal, caller must hold lock)

    private func resizeUnlocked(columns newCols: Int, rows newRows: Int) {
        var newGrid = Self.makeGrid(columns: newCols, rows: newRows)
        let copyRows = min(rows, newRows)
        let copyCols = min(columns, newCols)
        for row in 0..<copyRows {
            for col in 0..<copyCols {
                newGrid[row][col] = grid[row][col]
            }
        }
        grid = newGrid
        columns = newCols
        rows = newRows
        scrollBottom = newRows - 1
        scrollTop = 0
        cursorX = min(cursorX, newCols - 1)
        cursorY = min(cursorY, newRows - 1)
        for row in 0..<newRows { dirtyLines.insert(row) }
    }

    // MARK: - Scrollback access

    public var scrollbackLineCount: Int { scrollback.count }

    public func scrollbackLine(at index: Int) -> [Cell]? {
        guard index >= 0, index < scrollback.count else { return nil }
        return scrollback[index]
    }

    // MARK: - Grid access for rendering (called from main thread — lock protects state)

    public func line(at row: Int) -> [Cell] {
        lock.lock()
        defer { lock.unlock() }
        guard row >= 0, row < rows else { return [] }
        return grid[row]
    }

    public func resize(columns newCols: Int, rows newRows: Int) {
        lock.lock()
        defer { lock.unlock() }
        resizeUnlocked(columns: newCols, rows: newRows)
    }
}
```

- [ ] **Step 4: Run tests**

Run: `swift test --filter TerminalStateTests 2>&1`
Expected: All tests PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/Terminal/TerminalState.swift Tests/TerminalTests/TerminalStateTests.swift
git commit -m "feat: TerminalState with grid, cursor, print, erase, scroll, SGR, modes"
```

### Sub-task 5b: More TerminalState tests

- [ ] **Step 6: Write tests for cursor movement, erase, SGR, modes, scrollback**

Append to `TerminalStateTests.swift`:
```swift
// MARK: - Cursor movement

func testCursorUpDown() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.cursorDown(5))
    XCTAssertEqual(state.cursorY, 5)
    state.apply(.cursorUp(3))
    XCTAssertEqual(state.cursorY, 2)
}

func testCursorPosition() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.cursorPosition(row: 10, col: 20))
    XCTAssertEqual(state.cursorY, 9)   // 0-based
    XCTAssertEqual(state.cursorX, 19)  // 0-based
}

func testCursorClamps() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.cursorUp(100))
    XCTAssertEqual(state.cursorY, 0)
    state.apply(.cursorBackward(100))
    XCTAssertEqual(state.cursorX, 0)
}

// MARK: - Erase

func testEraseInDisplayAll() {
    var state = TerminalState(columns: 5, rows: 3)
    for c in "ABCDE" { state.apply(.print(c)) }
    state.apply(.eraseInDisplay(2))
    for col in 0..<5 {
        XCTAssertEqual(state.cellAt(row: 0, col: col).character, " ")
    }
}

func testEraseInLineRight() {
    var state = TerminalState(columns: 5, rows: 3)
    for c in "ABCDE" { state.apply(.print(c)) }
    state.apply(.cursorPosition(row: 1, col: 3)) // col 2 (0-based)
    state.apply(.eraseInLine(0))
    XCTAssertEqual(state.cellAt(row: 0, col: 0).character, "A")
    XCTAssertEqual(state.cellAt(row: 0, col: 1).character, "B")
    XCTAssertEqual(state.cellAt(row: 0, col: 2).character, " ")
}

// MARK: - SGR

func testSGRBold() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.sgr([1]))          // bold on
    state.apply(.print("B"))
    XCTAssertTrue(state.cellAt(row: 0, col: 0).attributes.contains(.bold))
}

func testSGRColor() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.sgr([31]))         // red fg
    state.apply(.print("R"))
    XCTAssertEqual(state.cellAt(row: 0, col: 0).fg, .indexed(1))
}

func testSGRReset() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.sgr([1, 31]))
    state.apply(.sgr([0]))
    state.apply(.print("X"))
    XCTAssertTrue(state.cellAt(row: 0, col: 0).attributes.isEmpty)
    XCTAssertEqual(state.cellAt(row: 0, col: 0).fg, .default)
}

func testSGR256Color() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.sgr([38, 5, 196]))
    state.apply(.print("C"))
    XCTAssertEqual(state.cellAt(row: 0, col: 0).fg, .indexed(196))
}

func testSGRTrueColor() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.sgr([38, 2, 255, 128, 0]))
    state.apply(.print("T"))
    XCTAssertEqual(state.cellAt(row: 0, col: 0).fg, .rgb(255, 128, 0))
}

// MARK: - Alternate screen

func testAlternateScreen() {
    var state = TerminalState(columns: 5, rows: 3)
    state.apply(.print("M"))
    state.apply(.setMode(1049, true))
    XCTAssertTrue(state.isAlternateScreen)
    XCTAssertEqual(state.cellAt(row: 0, col: 0).character, " ") // clean grid
    state.apply(.print("A"))
    state.apply(.setMode(1049, false))
    XCTAssertFalse(state.isAlternateScreen)
    XCTAssertEqual(state.cellAt(row: 0, col: 0).character, "M") // restored
}

// MARK: - Scrollback

func testScrollback() {
    var state = TerminalState(columns: 5, rows: 3)
    // Fill 3 rows, then one more line to trigger scroll
    for c in "AAAAA" { state.apply(.print(c)) }
    state.apply(.lineFeed); state.apply(.carriageReturn)
    for c in "BBBBB" { state.apply(.print(c)) }
    state.apply(.lineFeed); state.apply(.carriageReturn)
    for c in "CCCCC" { state.apply(.print(c)) }
    state.apply(.lineFeed); state.apply(.carriageReturn)
    // This lineFeed at row 2 should scroll "AAAAA" into scrollback
    XCTAssertEqual(state.scrollbackLineCount, 1)
    XCTAssertEqual(state.scrollbackLine(at: 0)?[0].character, "A")
}

// MARK: - Resize

func testResize() {
    var state = TerminalState(columns: 10, rows: 5)
    state.apply(.print("X"))
    state.resize(columns: 20, rows: 10)
    XCTAssertEqual(state.columns, 20)
    XCTAssertEqual(state.rows, 10)
    XCTAssertEqual(state.cellAt(row: 0, col: 0).character, "X")
}

// MARK: - Save/Restore cursor

func testSaveRestoreCursor() {
    var state = TerminalState(columns: 80, rows: 24)
    state.apply(.cursorPosition(row: 5, col: 10))
    state.apply(.saveCursor)
    state.apply(.cursorPosition(row: 1, col: 1))
    state.apply(.restoreCursor)
    XCTAssertEqual(state.cursorX, 9)
    XCTAssertEqual(state.cursorY, 4)
}
```

- [ ] **Step 7: Run all TerminalState tests**

Run: `swift test --filter TerminalStateTests 2>&1`
Expected: All tests PASS

- [ ] **Step 8: Commit**

```bash
git add Tests/TerminalTests/TerminalStateTests.swift
git commit -m "test: comprehensive TerminalState tests (cursor, erase, SGR, modes, scrollback)"
```

---

## Task 6: PTY.swift — forkpty Wrapper

**Files:**
- Create: `Sources/Terminal/PTY.swift`

No unit tests for PTY — it requires forking a real process. Will be integration-tested via TerminalSession in Task 7.

- [ ] **Step 1: Implement PTY**

```swift
import Foundation
import CTerminal

public final class PTY {
    public let masterFD: Int32
    public let childPID: pid_t
    private var dispatchIO: DispatchIO?
    private var isClosed = false

    public init(columns: UInt16, rows: UInt16, environment: [String: String] = [:]) throws {
        var winSize = winsize(
            ws_row: rows,
            ws_col: columns,
            ws_xpixel: 0,
            ws_ypixel: 0
        )

        var masterFD: Int32 = -1
        let pid = forkpty(&masterFD, nil, nil, &winSize)

        guard pid >= 0 else {
            throw PTYError.forkFailed(errno: errno)
        }

        if pid == 0 {
            // Child process
            var env = ProcessInfo.processInfo.environment
            env["TERM"] = "xterm-256color"
            env["LANG"] = "en_US.UTF-8"
            for (key, value) in environment {
                env[key] = value
            }
            let envp = env.map { "\($0.key)=\($0.value)" }
            let cEnvp = envp.map { strdup($0) } + [nil]
            defer { cEnvp.forEach { free($0) } }

            let shell = env["SHELL"] ?? "/bin/zsh"
            let cShell = strdup(shell)
            defer { free(cShell) }
            let argv: [UnsafeMutablePointer<CChar>?] = [cShell, strdup("-l"), nil]
            defer { argv.dropFirst().forEach { free($0) } }

            execve(shell, argv, cEnvp)
            _exit(1) // execve failed
        }

        // Parent process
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
                let bytes = Data(data)
                handler(bytes)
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
        var winSize = winsize(
            ws_row: rows,
            ws_col: columns,
            ws_xpixel: 0,
            ws_ypixel: 0
        )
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

    deinit {
        close()
    }
}

public enum PTYError: Error {
    case forkFailed(errno: Int32)
}
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/Terminal/PTY.swift
git commit -m "feat: PTY wrapper with forkpty, DispatchIO read, resize, cleanup"
```

---

## Task 7: TerminalSession — Orchestrator

**Files:**
- Create: `Sources/Terminal/TerminalSession.swift`

- [ ] **Step 1: Implement TerminalSession**

```swift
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

    // Throttling: accumulate state changes, notify at most once per frame
    private var pendingUpdate = false
    private let updateTimer: DispatchSourceTimer

    public init(columns: Int, rows: Int) {
        self.state = TerminalState(columns: columns, rows: rows)

        var sessionParser: VTParser!
        let state = self.state

        sessionParser = VTParser { action in
            state.apply(action)
            // Handle title separately
            if case .setWindowTitle = action {
                // Will be forwarded via delegate after batch
            }
        }
        self.parser = sessionParser

        updateTimer = DispatchSource.makeTimerSource(queue: .main)
        updateTimer.schedule(deadline: .now(), repeating: .milliseconds(16)) // ~60fps
        updateTimer.setEventHandler { [weak self] in
            self?.flushUpdates()
        }
        updateTimer.resume()
    }

    public func start() throws {
        let pty = try PTY(
            columns: UInt16(state.columns),
            rows: UInt16(state.rows)
        )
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
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/Terminal/TerminalSession.swift
git commit -m "feat: TerminalSession orchestrator with PTY + Parser + State + 60fps throttle"
```

---

## Task 8: TerminalNSView — CoreText Rendering + Keyboard

**Files:**
- Create: `Sources/TerminalUI/TerminalNSView.swift`

- [ ] **Step 1: Implement TerminalNSView**

```swift
import AppKit
import CoreText
import Terminal

public final class TerminalNSView: NSView {
    public weak var session: TerminalSession?

    // Font metrics
    private var font: NSFont
    private var cellWidth: CGFloat = 0
    private var cellHeight: CGFloat = 0
    private var descent: CGFloat = 0

    // Scroll offset into scrollback (0 = at bottom)
    private var scrollOffset: Int = 0

    // Selection
    private var selectionStart: (row: Int, col: Int)?
    private var selectionEnd: (row: Int, col: Int)?

    // ANSI 16 base colors (dark theme)
    private static let ansiColors: [NSColor] = [
        NSColor(sRGBRed: 0.0, green: 0.0, blue: 0.0, alpha: 1),       // 0 black
        NSColor(sRGBRed: 0.8, green: 0.2, blue: 0.2, alpha: 1),       // 1 red
        NSColor(sRGBRed: 0.2, green: 0.8, blue: 0.2, alpha: 1),       // 2 green
        NSColor(sRGBRed: 0.8, green: 0.8, blue: 0.2, alpha: 1),       // 3 yellow
        NSColor(sRGBRed: 0.2, green: 0.4, blue: 0.9, alpha: 1),       // 4 blue
        NSColor(sRGBRed: 0.8, green: 0.2, blue: 0.8, alpha: 1),       // 5 magenta
        NSColor(sRGBRed: 0.2, green: 0.8, blue: 0.8, alpha: 1),       // 6 cyan
        NSColor(sRGBRed: 0.8, green: 0.8, blue: 0.8, alpha: 1),       // 7 white
        NSColor(sRGBRed: 0.4, green: 0.4, blue: 0.4, alpha: 1),       // 8 bright black
        NSColor(sRGBRed: 1.0, green: 0.3, blue: 0.3, alpha: 1),       // 9 bright red
        NSColor(sRGBRed: 0.3, green: 1.0, blue: 0.3, alpha: 1),       // 10 bright green
        NSColor(sRGBRed: 1.0, green: 1.0, blue: 0.3, alpha: 1),       // 11 bright yellow
        NSColor(sRGBRed: 0.4, green: 0.5, blue: 1.0, alpha: 1),       // 12 bright blue
        NSColor(sRGBRed: 1.0, green: 0.3, blue: 1.0, alpha: 1),       // 13 bright magenta
        NSColor(sRGBRed: 0.3, green: 1.0, blue: 1.0, alpha: 1),       // 14 bright cyan
        NSColor(sRGBRed: 1.0, green: 1.0, blue: 1.0, alpha: 1),       // 15 bright white
    ]

    private let defaultFG = NSColor(sRGBRed: 0.9, green: 0.9, blue: 0.9, alpha: 1)
    private let defaultBG = NSColor(sRGBRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)
    private let cursorColor = NSColor(sRGBRed: 0.9, green: 0.9, blue: 0.9, alpha: 0.8)

    public init(font: NSFont? = nil) {
        self.font = font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        super.init(frame: .zero)
        computeFontMetrics()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func computeFontMetrics() {
        let ctFont = font as CTFont
        let ascent = CTFontGetAscent(ctFont)
        descent = CTFontGetDescent(ctFont)
        let leading = CTFontGetLeading(ctFont)
        cellHeight = ceil(ascent + descent + leading)

        // Measure "M" for width
        let attrStr = NSAttributedString(
            string: "M",
            attributes: [.font: font]
        )
        let line = CTLineCreateWithAttributedString(attrStr)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        cellWidth = ceil(bounds.width)
    }

    // MARK: - Layout

    public var terminalColumns: Int {
        max(Int(bounds.width / cellWidth), 1)
    }

    public var terminalRows: Int {
        max(Int(bounds.height / cellHeight), 1)
    }

    public override var isFlipped: Bool { true }

    public override var acceptsFirstResponder: Bool { true }

    // MARK: - Drawing

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext,
              let state = session?.state else {
            defaultBG.setFill()
            ctx?.fill(bounds)
            return
        }

        // Background fill
        defaultBG.setFill()
        ctx.fill(bounds)

        for row in 0..<state.rows {
            let line = state.line(at: row)
            let y = CGFloat(row) * cellHeight

            // Skip rows outside dirty rect
            let rowRect = CGRect(x: 0, y: y, width: bounds.width, height: cellHeight)
            guard rowRect.intersects(dirtyRect) else { continue }

            drawLine(line, row: row, y: y, in: ctx, state: state)
        }

        // Draw cursor
        if state.cursorVisible && scrollOffset == 0 {
            let cursorX = CGFloat(state.cursorX) * cellWidth
            let cursorY = CGFloat(state.cursorY) * cellHeight
            cursorColor.setFill()
            ctx.fill(CGRect(x: cursorX, y: cursorY, width: cellWidth, height: cellHeight))

            // Draw character under cursor with inverted color
            let cell = state.cellAt(row: state.cursorY, col: state.cursorX)
            if cell.character != " " {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: defaultBG
                ]
                let str = NSAttributedString(string: String(cell.character), attributes: attrs)
                let line = CTLineCreateWithAttributedString(str)
                ctx.textPosition = CGPoint(x: cursorX, y: cursorY + cellHeight - descent)
                CTLineDraw(line, ctx)
            }
        }
    }

    private func drawLine(_ cells: [Cell], row: Int, y: CGFloat, in ctx: CGContext, state: TerminalState) {
        // Draw background runs
        var col = 0
        while col < cells.count {
            let cell = cells[col]
            let bgColor = resolveColor(cell.bg, isBackground: true, attributes: cell.attributes)
            if bgColor != defaultBG {
                bgColor.setFill()
                ctx.fill(CGRect(
                    x: CGFloat(col) * cellWidth,
                    y: y,
                    width: cellWidth * CGFloat(cell.width == 2 ? 2 : 1),
                    height: cellHeight
                ))
            }
            col += 1
        }

        // Draw text
        var attrString = NSMutableAttributedString()
        var xPos: CGFloat = 0
        for cell in cells {
            if cell.character == " " && cell.attributes.isEmpty {
                xPos += cellWidth
                continue
            }
            let fgColor = resolveColor(cell.fg, isBackground: false, attributes: cell.attributes)
            var fontToUse = font
            if cell.attributes.contains(.bold) {
                fontToUse = NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .bold)
            }
            var attrs: [NSAttributedString.Key: Any] = [
                .font: fontToUse,
                .foregroundColor: fgColor
            ]
            if cell.attributes.contains(.underline) {
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if cell.attributes.contains(.italic) {
                if let italicDesc = fontToUse.fontDescriptor.withSymbolicTraits(.italic) {
                    fontToUse = NSFont(descriptor: italicDesc, size: font.pointSize) ?? fontToUse
                    attrs[.font] = fontToUse
                }
            }

            let str = NSAttributedString(string: String(cell.character), attributes: attrs)
            let ctLine = CTLineCreateWithAttributedString(str)
            ctx.textPosition = CGPoint(x: xPos, y: y + cellHeight - descent)
            CTLineDraw(ctLine, ctx)
            xPos += cellWidth
        }
    }

    private func resolveColor(_ color: TerminalColor, isBackground: Bool, attributes: CellAttributes) -> NSColor {
        let resolved: NSColor
        switch color {
        case .default:
            resolved = isBackground ? defaultBG : defaultFG
        case .indexed(let idx):
            if idx < 16 {
                resolved = Self.ansiColors[Int(idx)]
            } else if idx < 232 {
                // 6x6x6 color cube (indices 16-231)
                let ci = Int(idx) - 16
                let b = CGFloat(ci % 6) / 5.0
                let g = CGFloat((ci / 6) % 6) / 5.0
                let r = CGFloat(ci / 36) / 5.0
                resolved = NSColor(sRGBRed: r, green: g, blue: b, alpha: 1)
            } else {
                // Grayscale ramp (indices 232-255)
                let level = CGFloat(Int(idx) - 232) * 10.0 / 240.0 + 8.0 / 255.0
                resolved = NSColor(sRGBRed: level, green: level, blue: level, alpha: 1)
            }
        case .rgb(let r, let g, let b):
            // In P1, map to nearest ANSI — just use the rgb directly (CoreText handles it)
            resolved = NSColor(sRGBRed: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: 1)
        }

        if attributes.contains(.inverse) {
            return isBackground ? defaultFG : defaultBG
        }
        if attributes.contains(.dim) && !isBackground {
            return resolved.withAlphaComponent(0.5)
        }
        return resolved
    }

    // MARK: - Keyboard

    public override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            // Let system handle Cmd+C, Cmd+V etc.
            super.keyDown(with: event)
            return
        }

        if let data = keyEventToBytes(event) {
            session?.sendInput(data)
        }
    }

    private func keyEventToBytes(_ event: NSEvent) -> Data? {
        let modifiers = event.modifierFlags
        let keyCode = event.keyCode

        // Special keys
        switch keyCode {
        case 36: return Data([0x0D])           // Return
        case 51: return Data([0x7F])           // Backspace
        case 48: return Data([0x09])           // Tab
        case 53: return Data([0x1B])           // Escape
        case 123: return Data([0x1B, 0x5B, 0x44]) // Left
        case 124: return Data([0x1B, 0x5B, 0x43]) // Right
        case 125: return Data([0x1B, 0x5B, 0x42]) // Down
        case 126: return Data([0x1B, 0x5B, 0x41]) // Up
        case 115: return Data([0x1B, 0x5B, 0x48]) // Home
        case 119: return Data([0x1B, 0x5B, 0x46]) // End
        case 116: return Data([0x1B, 0x5B, 0x35, 0x7E]) // PageUp
        case 121: return Data([0x1B, 0x5B, 0x36, 0x7E]) // PageDown
        case 117: return Data([0x1B, 0x5B, 0x33, 0x7E]) // Delete (forward)
        default: break
        }

        // Control key combinations
        if modifiers.contains(.control), let chars = event.charactersIgnoringModifiers {
            if let scalar = chars.unicodeScalars.first {
                let value = scalar.value
                if value >= 0x61 && value <= 0x7A { // a-z
                    return Data([UInt8(value - 0x60)])
                }
            }
        }

        // Regular characters
        if let chars = event.characters, let data = chars.data(using: .utf8) {
            return data
        }

        return nil
    }

    // MARK: - IME support

    public override func insertText(_ string: Any, replacementRange: NSRange) {
        guard let str = string as? String else { return }
        session?.sendInput(str)
    }

    // MARK: - Mouse / Selection

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let col = Int(point.x / cellWidth)
        let row = Int(point.y / cellHeight)
        selectionStart = (row: row, col: col)
        selectionEnd = nil
        needsDisplay = true
    }

    public override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let col = min(max(Int(point.x / cellWidth), 0), terminalColumns - 1)
        let row = min(max(Int(point.y / cellHeight), 0), terminalRows - 1)
        selectionEnd = (row: row, col: col)
        needsDisplay = true
    }

    public override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2 {
            selectWord(at: event)
        } else if event.clickCount == 3 {
            selectLine(at: event)
        }
    }

    private func selectWord(at event: NSEvent) {
        guard let state = session?.state else { return }
        let point = convert(event.locationInWindow, from: nil)
        let col = Int(point.x / cellWidth)
        let row = Int(point.y / cellHeight)
        let line = state.line(at: row)
        guard col >= 0, col < line.count else { return }

        // Expand selection to word boundaries
        var startCol = col
        var endCol = col
        let wordChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        while startCol > 0 && line[startCol - 1].character.unicodeScalars.allSatisfy({ wordChars.contains($0) }) {
            startCol -= 1
        }
        while endCol < line.count - 1 && line[endCol + 1].character.unicodeScalars.allSatisfy({ wordChars.contains($0) }) {
            endCol += 1
        }
        selectionStart = (row: row, col: startCol)
        selectionEnd = (row: row, col: endCol)
        needsDisplay = true
    }

    private func selectLine(at event: NSEvent) {
        guard let state = session?.state else { return }
        let point = convert(event.locationInWindow, from: nil)
        let row = Int(point.y / cellHeight)
        selectionStart = (row: row, col: 0)
        selectionEnd = (row: row, col: state.columns - 1)
        needsDisplay = true
    }

    // MARK: - Copy / Paste

    @objc public func copy(_ sender: Any?) {
        guard let state = session?.state,
              let start = selectionStart,
              let end = selectionEnd else { return }

        var text = ""
        let (sRow, sCol) = (min(start.row, end.row), start.row <= end.row ? start.col : end.col)
        let (eRow, eCol) = (max(start.row, end.row), start.row <= end.row ? end.col : start.col)

        for row in sRow...eRow {
            let line = state.line(at: row)
            let colStart = row == sRow ? sCol : 0
            let colEnd = row == eRow ? eCol : line.count - 1
            for col in colStart...min(colEnd, line.count - 1) {
                text.append(line[col].character)
            }
            if row != eRow { text.append("\n") }
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text.trimmingCharacters(in: .whitespaces), forType: .string)
    }

    @objc public func paste(_ sender: Any?) {
        guard let str = NSPasteboard.general.string(forType: .string),
              let state = session?.state else { return }

        if state.bracketedPasteMode {
            session?.sendInput("\u{1B}[200~")
            session?.sendInput(str)
            session?.sendInput("\u{1B}[201~")
        } else {
            session?.sendInput(str)
        }
    }

    // MARK: - Scroll

    public override func scrollWheel(with event: NSEvent) {
        guard let state = session?.state else { return }
        let delta = Int(event.scrollingDeltaY / cellHeight)
        scrollOffset = max(0, min(scrollOffset - delta, state.scrollbackLineCount))
        needsDisplay = true
    }

    // MARK: - Public

    public func refresh() {
        needsDisplay = true
    }
}
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/TerminalUI/TerminalNSView.swift
git commit -m "feat: TerminalNSView with CoreText rendering, keyboard input, selection, scroll"
```

---

## Task 9: TerminalView (NSViewRepresentable) + MainWindow

**Files:**
- Replace: `Sources/TerminalUI/TerminalView.swift`
- Create: `Sources/Lume/MainWindow.swift`
- Update: `Sources/Lume/LumeApp.swift`

- [ ] **Step 1: Implement TerminalView (NSViewRepresentable)**

Replace `Sources/TerminalUI/TerminalView.swift`:
```swift
import SwiftUI
import AppKit
import Terminal

public struct TerminalView: NSViewRepresentable {
    public typealias NSViewType = TerminalNSView

    @Binding var session: TerminalSession?

    public init(session: Binding<TerminalSession?>) {
        self._session = session
    }

    public func makeNSView(context: Context) -> TerminalNSView {
        let nsView = TerminalNSView()
        nsView.session = session
        session?.delegate = context.coordinator
        context.coordinator.nsView = nsView
        return nsView
    }

    public func updateNSView(_ nsView: TerminalNSView, context: Context) {
        nsView.session = session
        session?.delegate = context.coordinator
        context.coordinator.nsView = nsView
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public class Coordinator: NSObject, TerminalSessionDelegate {
        weak var nsView: TerminalNSView?

        public func terminalSessionDidUpdateState(_ session: TerminalSession) {
            DispatchQueue.main.async { [weak self] in
                self?.nsView?.refresh()
            }
        }

        public func terminalSessionDidClose(_ session: TerminalSession) {
            // In P1: app just shows the last state. Multi-tab close handling in P2.
        }

        public func terminalSessionDidUpdateTitle(_ session: TerminalSession, title: String) {
            // Window title update — handled by MainWindow in P2.
        }
    }
}
```

- [ ] **Step 2: Implement MainWindow**

Create `Sources/Lume/MainWindow.swift`:
```swift
import SwiftUI
import Terminal
import TerminalUI

struct MainWindow: View {
    @State private var session: TerminalSession?

    var body: some View {
        GeometryReader { geometry in
            TerminalView(session: $session)
                .onAppear {
                    startSession(width: geometry.size.width, height: geometry.size.height)
                }
                .onChange(of: geometry.size) { _, newSize in
                    resizeSession(width: newSize.width, height: newSize.height)
                }
        }
        .frame(minWidth: 600, minHeight: 400)
        .background(Color(nsColor: NSColor(sRGBRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)))
    }

    private func startSession(width: CGFloat, height: CGFloat) {
        let cols = max(Int(width / 8), 80)  // Approximate; real cellWidth comes from NSView
        let rows = max(Int(height / 17), 24)
        let session = TerminalSession(columns: cols, rows: rows)
        self.session = session
        do {
            try session.start()
        } catch {
            print("Failed to start terminal session: \(error)")
        }
    }

    private func resizeSession(width: CGFloat, height: CGFloat) {
        let cols = max(Int(width / 8), 1)
        let rows = max(Int(height / 17), 1)
        session?.resize(columns: cols, rows: rows)
    }
}
```

- [ ] **Step 3: Update LumeApp.swift**

Replace `Sources/Lume/LumeApp.swift`:
```swift
import SwiftUI

@main
struct LumeApp: App {
    var body: some Scene {
        WindowGroup {
            MainWindow()
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 800, height: 500)
    }
}
```

- [ ] **Step 4: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 5: Commit**

```bash
git add Sources/TerminalUI/TerminalView.swift Sources/Lume/MainWindow.swift Sources/Lume/LumeApp.swift
git commit -m "feat: TerminalView NSViewRepresentable, MainWindow, LumeApp entry point"
```

---

## Task 10: Integration Test — Manual Smoke Test

- [ ] **Step 1: Run all unit tests**

Run: `swift test 2>&1`
Expected: All tests PASS

- [ ] **Step 2: Build and run the app**

Run: `swift build 2>&1 && echo "Build OK"`
Expected: Build OK

- [ ] **Step 3: Launch for manual testing**

Run: `swift run Lume`

Test the following manually:
1. Window opens with dark background
2. Shell prompt appears (zsh)
3. Type `echo "Hello World"` — text appears and output shows
4. Type `ls` — directory listing with colors
5. Arrow keys navigate in shell (if zsh line editor active)
6. Ctrl+C sends interrupt
7. Resize window — content reflows
8. `vim` opens in alternate screen, `:q` returns
9. Cmd+C / Cmd+V copy-paste works
10. Scroll up with trackpad to see scrollback

- [ ] **Step 4: Commit any fixes needed**

```bash
git add -A
git commit -m "fix: integration fixes from manual smoke test"
```

---

## Task 11: Window Title via OSC

Window title is already handled: `TerminalState.windowTitle` is set by `.setWindowTitle` in `apply()` (added in Task 5). This task wires it to the actual window.

**Files:**
- Modify: `Sources/Lume/MainWindow.swift`

- [ ] **Step 1: Add title observation to MainWindow**

In `MainWindow.swift`, add `.navigationTitle` to the body:
```swift
    var body: some View {
        GeometryReader { geometry in
            TerminalView(session: $session)
                .onAppear {
                    startSession(width: geometry.size.width, height: geometry.size.height)
                }
                .onChange(of: geometry.size) { _, newSize in
                    resizeSession(width: newSize.width, height: newSize.height)
                }
        }
        .frame(minWidth: 600, minHeight: 400)
        .background(Color(nsColor: NSColor(sRGBRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)))
        .navigationTitle(session?.state.windowTitle ?? "Lume")
    }
```

- [ ] **Step 2: Verify build**

Run: `swift build 2>&1`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add Sources/Lume/MainWindow.swift
git commit -m "feat: window title updates via OSC 0/2"
```

---

## Task 12: Final Cleanup + README

- [ ] **Step 1: Add .gitignore**

Create `.gitignore`:
```
.build/
.swiftpm/
*.xcodeproj
xcuserdata/
DerivedData/
.DS_Store
```

- [ ] **Step 2: Run full test suite**

Run: `swift test 2>&1`
Expected: All tests PASS

- [ ] **Step 3: Final commit**

```bash
git add .gitignore
git commit -m "chore: add .gitignore for SPM build artifacts"
```
