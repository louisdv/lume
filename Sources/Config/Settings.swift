import Foundation

public enum CursorStyle: String, Sendable {
    case block
    case underline
    case bar
}

public struct Settings: Sendable {
    public let fontFamily: String
    public let fontSize: Double
    public let lineSpacing: Double
    public let windowOpacity: Double
    public let windowPadding: Int
    public let scrollback: Int
    public let boldIsBright: Bool
    public let cursorStyle: CursorStyle
    public let cursorBlink: Bool
    public let themeName: String

    public static let defaults = Settings(
        fontFamily: "SF Mono",
        fontSize: 13.0,
        lineSpacing: 1.2,
        windowOpacity: 1.0,
        windowPadding: 4,
        scrollback: 10_000,
        boldIsBright: true,
        cursorStyle: .block,
        cursorBlink: false,
        themeName: "lume-light"
    )

    public static func from(toml: [String: Any]) -> Settings {
        let d = defaults

        let font = toml["font"] as? [String: Any]
        let window = toml["window"] as? [String: Any]
        let terminal = toml["terminal"] as? [String: Any]
        let theme = toml["theme"] as? [String: Any]

        let opacity = (window?["opacity"] as? Double) ?? d.windowOpacity
        let clampedOpacity = min(1.0, max(0.5, opacity))

        let cursorStr = (terminal?["cursor_style"] as? String) ?? d.cursorStyle.rawValue
        let cursor = CursorStyle(rawValue: cursorStr) ?? d.cursorStyle

        return Settings(
            fontFamily: (font?["family"] as? String) ?? d.fontFamily,
            fontSize: (font?["size"] as? Double) ?? d.fontSize,
            lineSpacing: (font?["line_spacing"] as? Double) ?? d.lineSpacing,
            windowOpacity: clampedOpacity,
            windowPadding: (window?["padding"] as? Int) ?? d.windowPadding,
            scrollback: (terminal?["scrollback"] as? Int) ?? d.scrollback,
            boldIsBright: (terminal?["bold_is_bright"] as? Bool) ?? d.boldIsBright,
            cursorStyle: cursor,
            cursorBlink: (terminal?["cursor_blink"] as? Bool) ?? d.cursorBlink,
            themeName: (theme?["name"] as? String) ?? d.themeName
        )
    }

    public static func load() -> Settings {
        let configDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/lume")
        let configFile = configDir.appendingPathComponent("config.toml")

        if !FileManager.default.fileExists(atPath: configFile.path) {
            try? FileManager.default.createDirectory(at: configDir, withIntermediateDirectories: true)
            try? Self.defaultConfigContent.write(to: configFile, atomically: true, encoding: .utf8)
            return defaults
        }

        guard let content = try? String(contentsOf: configFile, encoding: .utf8) else {
            return defaults
        }

        let parsed = TOMLParser.parse(content)
        return Settings.from(toml: parsed)
    }

    public func resolveTheme() -> Theme {
        if let builtin = Theme.builtin(named: themeName) {
            return builtin
        }
        let path = (themeName as NSString).expandingTildeInPath
        if let content = try? String(contentsOfFile: path, encoding: .utf8) {
            let parsed = TOMLParser.parse(content)
            if let theme = Theme.from(toml: parsed) {
                return theme
            }
        }
        return Theme.builtin(named: "lume-light")!
    }

    private static let defaultConfigContent = """
    # Lume Terminal Configuration
    # Edit this file and relaunch Lume to apply changes.

    [font]
    family = "SF Mono"
    size = 13.0
    line_spacing = 1.2

    [window]
    opacity = 1.0               # 0.5–1.0
    padding = 4                 # pixels

    [terminal]
    scrollback = 10000
    bold_is_bright = true
    cursor_style = "block"      # block, underline, bar
    cursor_blink = false

    [theme]
    name = "lume-light"         # lume-light, lume-dark, catppuccin-mocha, or path to .toml

    # --- Custom theme example (save as separate .toml and set name = "/path/to/theme.toml") ---
    #
    # [colors]
    # foreground = "#EBDBB2"
    # background = "#282828"
    # cursor = "#EBDBB2"
    # selection = "#504945"
    #
    # [colors.ansi]
    # black = "#282828"
    # red = "#CC241D"
    # green = "#98971A"
    # yellow = "#D79921"
    # blue = "#458588"
    # magenta = "#B16286"
    # cyan = "#689D6A"
    # white = "#A89984"
    # bright_black = "#928374"
    # bright_red = "#FB4934"
    # bright_green = "#B8BB26"
    # bright_yellow = "#FABD2F"
    # bright_blue = "#83A598"
    # bright_magenta = "#D3869B"
    # bright_cyan = "#8EC07C"
    # bright_white = "#EBDBB2"
    """
}
