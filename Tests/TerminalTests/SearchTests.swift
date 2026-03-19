import Testing
@testable import Terminal

struct SearchTests {
    @Test func literalSearchFindsMatch() {
        let lines = ["Hello World", "Goodbye World", "Hello Again"]
        let matches = TerminalSearch.search(query: "Hello", in: lines, useRegex: false)
        #expect(matches.count == 2)
        #expect(matches[0].line == 0)
        #expect(matches[0].range == 0..<5)
        #expect(matches[1].line == 2)
        #expect(matches[1].range == 0..<5)
    }

    @Test func literalSearchNoMatch() {
        let lines = ["Hello World"]
        let matches = TerminalSearch.search(query: "xyz", in: lines, useRegex: false)
        #expect(matches.isEmpty)
    }

    @Test func literalSearchEmptyQuery() {
        let lines = ["Hello World"]
        let matches = TerminalSearch.search(query: "", in: lines, useRegex: false)
        #expect(matches.isEmpty)
    }

    @Test func smartCaseInsensitive() {
        let lines = ["Hello World"]
        let matches = TerminalSearch.search(query: "hello", in: lines, useRegex: false)
        #expect(matches.count == 1)
    }

    @Test func smartCaseSensitive() {
        let lines = ["Hello World", "hello world"]
        let matches = TerminalSearch.search(query: "Hello", in: lines, useRegex: false)
        #expect(matches.count == 1)
        #expect(matches[0].line == 0)
    }

    @Test func regexSearch() {
        let lines = ["error: line 42", "warning: line 7", "error: line 100"]
        let matches = TerminalSearch.search(query: "error.*\\d+", in: lines, useRegex: true)
        #expect(matches.count == 2)
    }

    @Test func regexSearchInvalid() {
        let lines = ["Hello"]
        let matches = TerminalSearch.search(query: "[invalid", in: lines, useRegex: true)
        #expect(matches.isEmpty)
    }

    @Test func multipleMatchesPerLine() {
        let lines = ["aba aba aba"]
        let matches = TerminalSearch.search(query: "aba", in: lines, useRegex: false)
        #expect(matches.count == 3)
        #expect(matches[0].range == 0..<3)
        #expect(matches[1].range == 4..<7)
        #expect(matches[2].range == 8..<11)
    }

    @Test func regexSmartCaseInsensitive() {
        let lines = ["Hello World"]
        let matches = TerminalSearch.search(query: "hello", in: lines, useRegex: true)
        #expect(matches.count == 1)
    }

    @Test func regexSmartCaseSensitive() {
        let lines = ["Hello World", "hello world"]
        let matches = TerminalSearch.search(query: "Hello", in: lines, useRegex: true)
        #expect(matches.count == 1)
        #expect(matches[0].line == 0)
    }
}
