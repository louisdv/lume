public enum TerminalColor: Equatable, Sendable {
    case `default`
    case indexed(UInt8)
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
