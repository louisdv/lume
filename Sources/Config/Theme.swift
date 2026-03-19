import Foundation

public struct Theme: Sendable {
    public let foreground: String
    public let background: String
    public let cursor: String
    public let selection: String
    public let ansi: [String]  // count == 16

    public static func parseHex(_ hex: String) -> (UInt8, UInt8, UInt8)? {
        var h = hex
        if h.hasPrefix("#") { h = String(h.dropFirst()) }
        guard h.count == 6 else { return nil }
        guard let val = UInt32(h, radix: 16) else { return nil }
        let r = UInt8((val >> 16) & 0xFF)
        let g = UInt8((val >> 8) & 0xFF)
        let b = UInt8(val & 0xFF)
        return (r, g, b)
    }

    public static func builtin(named name: String) -> Theme? {
        switch name {
        case "lume-light": return lumeLight
        case "lume-dark": return lumeDark
        case "catppuccin-mocha": return catppuccinMocha
        default: return nil
        }
    }

    private static let lumeLight = Theme(
        foreground: "#3C3836",
        background: "#FBF1C7",
        cursor: "#3C3836",
        selection: "#D5C4A1",
        ansi: [
            "#282828", "#CC241D", "#98971A", "#D79921",
            "#458588", "#B16286", "#689D6A", "#A89984",
            "#928374", "#FB4934", "#B8BB26", "#FABD2F",
            "#83A598", "#D3869B", "#8EC07C", "#EBDBB2",
        ]
    )

    private static let lumeDark = Theme(
        foreground: "#EBDBB2",
        background: "#1D2021",
        cursor: "#EBDBB2",
        selection: "#504945",
        ansi: [
            "#282828", "#CC241D", "#98971A", "#D79921",
            "#458588", "#B16286", "#689D6A", "#A89984",
            "#928374", "#FB4934", "#B8BB26", "#FABD2F",
            "#83A598", "#D3869B", "#8EC07C", "#EBDBB2",
        ]
    )

    private static let catppuccinMocha = Theme(
        foreground: "#CDD6F4",
        background: "#1E1E2E",
        cursor: "#F5E0DC",
        selection: "#585B70",
        ansi: [
            "#45475A", "#F38BA8", "#A6E3A1", "#F9E2AF",
            "#89B4FA", "#F5C2E7", "#94E2D5", "#BAC2DE",
            "#585B70", "#F38BA8", "#A6E3A1", "#F9E2AF",
            "#89B4FA", "#F5C2E7", "#94E2D5", "#A6ADC8",
        ]
    )

    public static func from(toml: [String: Any]) -> Theme? {
        guard let colors = toml["colors"] as? [String: Any],
              let fg = colors["foreground"] as? String,
              let bg = colors["background"] as? String,
              let cur = colors["cursor"] as? String,
              let sel = colors["selection"] as? String,
              let ansiDict = colors["ansi"] as? [String: Any] else {
            return nil
        }

        let ansiKeys = [
            "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
            "bright_black", "bright_red", "bright_green", "bright_yellow",
            "bright_blue", "bright_magenta", "bright_cyan", "bright_white",
        ]

        var ansiColors: [String] = []
        for key in ansiKeys {
            guard let color = ansiDict[key] as? String else { return nil }
            ansiColors.append(color)
        }

        return Theme(foreground: fg, background: bg, cursor: cur, selection: sel, ansi: ansiColors)
    }
}
