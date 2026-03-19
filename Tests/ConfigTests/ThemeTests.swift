import Testing
@testable import Config

struct ThemeTests {
    @Test func builtinLumeLight() {
        let theme = Theme.builtin(named: "lume-light")
        #expect(theme != nil)
        #expect(theme!.foreground == "#3C3836")
        #expect(theme!.background == "#FBF1C7")
        #expect(theme!.ansi.count == 16)
    }

    @Test func builtinLumeDark() {
        let theme = Theme.builtin(named: "lume-dark")
        #expect(theme != nil)
        #expect(theme!.background == "#1D2021")
    }

    @Test func builtinCatppuccinMocha() {
        let theme = Theme.builtin(named: "catppuccin-mocha")
        #expect(theme != nil)
        #expect(theme!.background == "#1E1E2E")
    }

    @Test func unknownBuiltinReturnsNil() {
        let theme = Theme.builtin(named: "nonexistent")
        #expect(theme == nil)
    }

    @Test func parseHexColor() {
        let (r, g, b) = Theme.parseHex("#FF8000")!
        #expect(r == 255)
        #expect(g == 128)
        #expect(b == 0)
    }

    @Test func parseHexColorInvalid() {
        #expect(Theme.parseHex("not-a-color") == nil)
        #expect(Theme.parseHex("#GG0000") == nil)
    }

    @Test func themeFromTOML() {
        let toml: [String: Any] = [
            "colors": [
                "foreground": "#FFFFFF",
                "background": "#000000",
                "cursor": "#FFFFFF",
                "selection": "#444444",
                "ansi": [
                    "black": "#000000",
                    "red": "#CC0000",
                    "green": "#00CC00",
                    "yellow": "#CCCC00",
                    "blue": "#0000CC",
                    "magenta": "#CC00CC",
                    "cyan": "#00CCCC",
                    "white": "#CCCCCC",
                    "bright_black": "#555555",
                    "bright_red": "#FF0000",
                    "bright_green": "#00FF00",
                    "bright_yellow": "#FFFF00",
                    "bright_blue": "#0000FF",
                    "bright_magenta": "#FF00FF",
                    "bright_cyan": "#00FFFF",
                    "bright_white": "#FFFFFF",
                ] as [String: Any]
            ] as [String: Any]
        ]
        let theme = Theme.from(toml: toml)
        #expect(theme != nil)
        #expect(theme!.foreground == "#FFFFFF")
        #expect(theme!.ansi.count == 16)
        #expect(theme!.ansi[1] == "#CC0000")
    }

    @Test func defaultSettings() {
        let s = Settings.defaults
        #expect(s.fontFamily == "SF Mono")
        #expect(s.fontSize == 13.0)
        #expect(s.scrollback == 10000)
        #expect(s.themeName == "lume-light")
        #expect(s.cursorStyle == .block)
        #expect(s.cursorBlink == false)
        #expect(s.boldIsBright == true)
    }

    @Test func settingsFromTOML() {
        let toml = """
        [font]
        family = "JetBrains Mono"
        size = 15.0

        [terminal]
        scrollback = 5000
        cursor_style = "bar"
        cursor_blink = true

        [theme]
        name = "catppuccin-mocha"
        """
        let parsed = TOMLParser.parse(toml)
        let s = Settings.from(toml: parsed)
        #expect(s.fontFamily == "JetBrains Mono")
        #expect(s.fontSize == 15.0)
        #expect(s.scrollback == 5000)
        #expect(s.cursorStyle == .bar)
        #expect(s.cursorBlink == true)
        #expect(s.themeName == "catppuccin-mocha")
    }

    @Test func settingsPartialOverride() {
        let toml = """
        [terminal]
        scrollback = 20000
        """
        let parsed = TOMLParser.parse(toml)
        let s = Settings.from(toml: parsed)
        #expect(s.scrollback == 20000)
        #expect(s.fontFamily == "SF Mono")
        #expect(s.themeName == "lume-light")
    }
}
