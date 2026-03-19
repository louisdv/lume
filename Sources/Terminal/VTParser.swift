public final class VTParser {
    public typealias Handler = (VTAction) -> Void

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

    private var state: State = .ground
    private let handler: Handler

    // UTF-8 accumulation
    private var utf8Buffer: [UInt8] = []
    private var utf8Remaining: Int = 0

    // CSI accumulation
    private var csiParams: [Int] = []
    private var currentParam: Int = 0
    private var hasCurrentParam: Bool = false
    private var csiPrivate: Bool = false

    // OSC accumulation
    private var oscBuffer: [UInt8] = []

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    public func feed(_ bytes: [UInt8]) {
        for byte in bytes {
            processByte(byte)
        }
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

    // MARK: - Ground state

    private func processGround(_ byte: UInt8) {
        switch byte {
        case 0x1B:
            state = .escape
        case 0x07:
            handler(.bell)
        case 0x08:
            handler(.backspace)
        case 0x09:
            handler(.tab)
        case 0x0A, 0x0B, 0x0C:
            handler(.lineFeed)
        case 0x0D:
            handler(.carriageReturn)
        case 0x20...0x7E:
            handler(.print(Character(UnicodeScalar(byte))))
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
            break
        }
    }

    // MARK: - UTF-8

    private func processUTF8(_ byte: UInt8) {
        guard byte & 0xC0 == 0x80 else {
            // Invalid continuation byte, abort and reprocess
            utf8Buffer = []
            utf8Remaining = 0
            state = .ground
            processByte(byte)
            return
        }
        utf8Buffer.append(byte)
        utf8Remaining -= 1
        if utf8Remaining == 0 {
            if let str = String(bytes: utf8Buffer, encoding: .utf8),
               let char = str.first {
                handler(.print(char))
            }
            utf8Buffer = []
            state = .ground
        }
    }

    // MARK: - Escape

    private func processEscape(_ byte: UInt8) {
        switch byte {
        case 0x5B: // [
            csiParams = []
            currentParam = 0
            hasCurrentParam = false
            csiPrivate = false
            state = .csiEntry
        case 0x5D: // ]
            oscBuffer = []
            state = .oscString
        case 0x44: // D
            handler(.index)
            state = .ground
        case 0x4D: // M
            handler(.reverseIndex)
            state = .ground
        case 0x37: // 7
            handler(.saveCursor)
            state = .ground
        case 0x38: // 8
            handler(.restoreCursor)
            state = .ground
        case 0x28, 0x29, 0x2A, 0x2B: // ( ) * +
            state = .escapeIntermediate
        default:
            state = .ground
        }
    }

    // MARK: - Escape intermediate

    private func processEscapeIntermediate(_ byte: UInt8) {
        // Consume the charset designation byte and emit action
        handler(.designateCharset)
        state = .ground
    }

    // MARK: - CSI

    private func processCSIEntry(_ byte: UInt8) {
        switch byte {
        case 0x3F: // ?
            csiPrivate = true
            state = .csiParam
        case 0x30...0x39: // 0-9
            currentParam = Int(byte - 0x30)
            hasCurrentParam = true
            state = .csiParam
        case 0x3B: // ;
            csiParams.append(0)
            state = .csiParam
        case 0x20...0x2F: // intermediate bytes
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
        case 0x30...0x39: // 0-9
            currentParam = currentParam * 10 + Int(byte - 0x30)
            hasCurrentParam = true
        case 0x3B: // ;
            csiParams.append(hasCurrentParam ? currentParam : 0)
            currentParam = 0
            hasCurrentParam = false
        case 0x20...0x2F: // intermediate bytes
            if hasCurrentParam {
                csiParams.append(currentParam)
                currentParam = 0
                hasCurrentParam = false
            }
            state = .csiIntermediate
        case 0x40...0x7E: // final byte
            if hasCurrentParam {
                csiParams.append(currentParam)
            }
            dispatchCSI(byte)
            state = .ground
        default:
            state = .ground
        }
    }

    private func processCSIIntermediate(_ byte: UInt8) {
        switch byte {
        case 0x20...0x2F:
            break // collect intermediates
        case 0x40...0x7E:
            // Dispatch with intermediate (we ignore these for now)
            state = .ground
        default:
            state = .ground
        }
    }

    private func dispatchCSI(_ finalByte: UInt8) {
        if csiPrivate {
            dispatchCSIPrivate(finalByte)
            return
        }

        switch finalByte {
        case 0x41: // A - CUU
            handler(.cursorUp(param(0, default: 1)))
        case 0x42: // B - CUD
            handler(.cursorDown(param(0, default: 1)))
        case 0x43: // C - CUF
            handler(.cursorForward(param(0, default: 1)))
        case 0x44: // D - CUB
            handler(.cursorBackward(param(0, default: 1)))
        case 0x47: // G - CHA
            handler(.cursorCharAbsolute(param(0, default: 1)))
        case 0x48, 0x66: // H, f - CUP
            handler(.cursorPosition(row: param(0, default: 1), col: param(1, default: 1)))
        case 0x4A: // J - ED
            handler(.eraseInDisplay(param(0, default: 0)))
        case 0x4B: // K - EL
            handler(.eraseInLine(param(0, default: 0)))
        case 0x53: // S - SU
            handler(.scrollUp(param(0, default: 1)))
        case 0x54: // T - SD
            handler(.scrollDown(param(0, default: 1)))
        case 0x64: // d - VPA
            handler(.cursorLineAbsolute(param(0, default: 1)))
        case 0x6D: // m - SGR
            if csiParams.isEmpty {
                handler(.sgr([0]))
            } else {
                handler(.sgr(csiParams))
            }
        case 0x72: // r - DECSTBM
            handler(.setScrollRegion(top: param(0, default: 1), bottom: param(1, default: 1)))
        default:
            break
        }
    }

    private func dispatchCSIPrivate(_ finalByte: UInt8) {
        switch finalByte {
        case 0x68: // h - DECSET
            handler(.setMode(param(0, default: 0), true))
        case 0x6C: // l - DECRST
            handler(.setMode(param(0, default: 0), false))
        default:
            break
        }
    }

    private func param(_ index: Int, default defaultValue: Int) -> Int {
        guard index < csiParams.count else { return defaultValue }
        let val = csiParams[index]
        return val == 0 && defaultValue > 0 ? defaultValue : val
    }

    // MARK: - OSC

    private func processOSC(_ byte: UInt8) {
        switch byte {
        case 0x07: // BEL - terminate
            dispatchOSC()
            state = .ground
        case 0x1B: // ESC - could be ST (ESC \)
            dispatchOSC()
            state = .escape
        default:
            oscBuffer.append(byte)
        }
    }

    private func dispatchOSC() {
        guard let str = String(bytes: oscBuffer, encoding: .utf8) else { return }
        // Parse "N;payload" format
        guard let semicolonIdx = str.firstIndex(of: ";") else { return }
        let codeStr = str[str.startIndex..<semicolonIdx]
        guard let code = Int(codeStr) else { return }
        let payload = String(str[str.index(after: semicolonIdx)...])

        switch code {
        case 0, 1, 2:
            handler(.setWindowTitle(payload))
        default:
            break
        }
    }
}
