import Foundation

public struct SearchMatch: Equatable, Sendable {
    public let line: Int
    public let range: Range<Int>
}

public enum TerminalSearch {
    public static func search(query: String, in lines: [String], useRegex: Bool) -> [SearchMatch] {
        guard !query.isEmpty else { return [] }

        let caseSensitive = query.contains(where: { $0.isUppercase })

        if useRegex {
            return regexSearch(pattern: query, in: lines, caseSensitive: caseSensitive)
        } else {
            return literalSearch(query: query, in: lines, caseSensitive: caseSensitive)
        }
    }

    private static func literalSearch(query: String, in lines: [String], caseSensitive: Bool) -> [SearchMatch] {
        var matches: [SearchMatch] = []
        let needle = caseSensitive ? query : query.lowercased()

        for (lineIdx, line) in lines.enumerated() {
            let haystack = caseSensitive ? line : line.lowercased()
            var searchStart = haystack.startIndex
            while let foundRange = haystack.range(of: needle, range: searchStart..<haystack.endIndex) {
                let startCol = haystack.distance(from: haystack.startIndex, to: foundRange.lowerBound)
                let endCol = haystack.distance(from: haystack.startIndex, to: foundRange.upperBound)
                matches.append(SearchMatch(line: lineIdx, range: startCol..<endCol))
                searchStart = foundRange.upperBound
                if searchStart >= haystack.endIndex { break }
            }
        }
        return matches
    }

    private static func regexSearch(pattern: String, in lines: [String], caseSensitive: Bool) -> [SearchMatch] {
        var options: NSRegularExpression.Options = []
        if !caseSensitive {
            options.insert(.caseInsensitive)
        }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return []
        }

        var matches: [SearchMatch] = []
        for (lineIdx, line) in lines.enumerated() {
            let nsLine = line as NSString
            let results = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            for result in results {
                let range = result.range
                matches.append(SearchMatch(line: lineIdx, range: range.location..<(range.location + range.length)))
            }
        }
        return matches
    }
}
