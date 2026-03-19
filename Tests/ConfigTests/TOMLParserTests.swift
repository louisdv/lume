import Testing
@testable import Config

struct TOMLParserTests {
    @Test func emptyInput() {
        let result = TOMLParser.parse("")
        #expect(result.isEmpty)
    }

    @Test func commentOnlyLines() {
        let toml = """
        # This is a comment
        # Another comment
        """
        let result = TOMLParser.parse(toml)
        #expect(result.isEmpty)
    }

    @Test func stringValue() {
        let toml = """
        name = "hello"
        """
        let result = TOMLParser.parse(toml)
        #expect(result["name"] as? String == "hello")
    }

    @Test func integerValue() {
        let toml = """
        count = 42
        """
        let result = TOMLParser.parse(toml)
        #expect(result["count"] as? Int == 42)
    }

    @Test func floatValue() {
        let toml = """
        ratio = 3.14
        """
        let result = TOMLParser.parse(toml)
        let val = result["ratio"] as? Double
        #expect(val != nil)
        #expect(abs(val! - 3.14) < 0.001)
    }

    @Test func boolValues() {
        let toml = """
        enabled = true
        disabled = false
        """
        let result = TOMLParser.parse(toml)
        #expect(result["enabled"] as? Bool == true)
        #expect(result["disabled"] as? Bool == false)
    }

    @Test func table() {
        let toml = """
        [font]
        family = "SF Mono"
        size = 13.0
        """
        let result = TOMLParser.parse(toml)
        let font = result["font"] as? [String: Any]
        #expect(font?["family"] as? String == "SF Mono")
        let size = font?["size"] as? Double
        #expect(size != nil)
        #expect(abs(size! - 13.0) < 0.001)
    }

    @Test func nestedTable() {
        let toml = """
        [colors.ansi]
        red = "#CC241D"
        """
        let result = TOMLParser.parse(toml)
        let colors = result["colors"] as? [String: Any]
        let ansi = colors?["ansi"] as? [String: Any]
        #expect(ansi?["red"] as? String == "#CC241D")
    }

    @Test func inlineComment() {
        let toml = """
        size = 13 # comment
        """
        let result = TOMLParser.parse(toml)
        #expect(result["size"] as? Int == 13)
    }

    @Test func multipleTables() {
        let toml = """
        [font]
        family = "SF Mono"

        [window]
        opacity = 1.0
        """
        let result = TOMLParser.parse(toml)
        let font = result["font"] as? [String: Any]
        #expect(font?["family"] as? String == "SF Mono")
        let window = result["window"] as? [String: Any]
        let opacity = window?["opacity"] as? Double
        #expect(opacity != nil)
        #expect(abs(opacity! - 1.0) < 0.001)
    }

    @Test func blankLines() {
        let toml = """
        name = "test"

        count = 5
        """
        let result = TOMLParser.parse(toml)
        #expect(result["name"] as? String == "test")
        #expect(result["count"] as? Int == 5)
    }

    @Test func stringWithSpaces() {
        let toml = """
        title = "Hello World"
        """
        let result = TOMLParser.parse(toml)
        #expect(result["title"] as? String == "Hello World")
    }

    @Test func stringWithHash() {
        let toml = """
        color = "#FF0000"
        """
        let result = TOMLParser.parse(toml)
        #expect(result["color"] as? String == "#FF0000")
    }

    @Test func fullConfigExample() {
        let toml = """
        [font]
        family = "SF Mono"
        size = 13.0
        line_spacing = 1.2

        [window]
        opacity = 1.0
        padding = 4

        [terminal]
        scrollback = 10000
        bold_is_bright = true
        cursor_style = "block"
        cursor_blink = false

        [theme]
        name = "lume-light"
        """
        let result = TOMLParser.parse(toml)
        let font = result["font"] as? [String: Any]
        #expect(font?["family"] as? String == "SF Mono")
        let terminal = result["terminal"] as? [String: Any]
        #expect(terminal?["scrollback"] as? Int == 10000)
        #expect(terminal?["bold_is_bright"] as? Bool == true)
        let theme = result["theme"] as? [String: Any]
        #expect(theme?["name"] as? String == "lume-light")
    }
}
