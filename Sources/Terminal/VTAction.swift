public enum VTAction: Equatable, Sendable {
    case print(Character)
    case carriageReturn
    case lineFeed
    case backspace
    case tab
    case bell
    case cursorUp(Int)
    case cursorDown(Int)
    case cursorForward(Int)
    case cursorBackward(Int)
    case cursorPosition(row: Int, col: Int)
    case cursorCharAbsolute(Int)
    case cursorLineAbsolute(Int)
    case eraseInDisplay(Int)
    case eraseInLine(Int)
    case sgr([Int])
    case scrollUp(Int)
    case scrollDown(Int)
    case setScrollRegion(top: Int, bottom: Int)
    case setMode(Int, Bool)
    case setWindowTitle(String)
    case index
    case reverseIndex
    case designateCharset
    case saveCursor
    case restoreCursor
}
