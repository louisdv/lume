import Foundation

public enum TOMLParser {
    public static func parse(_ input: String) -> [String: Any] {
        var root: [String: Any] = [:]
        var currentPath: [String] = []

        for line in input.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }

            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                let header = String(trimmed.dropFirst().dropLast())
                    .trimmingCharacters(in: .whitespaces)
                currentPath = header.components(separatedBy: ".")
                ensurePath(&root, path: currentPath)
                continue
            }

            guard let eqIdx = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[trimmed.startIndex..<eqIdx])
                .trimmingCharacters(in: .whitespaces)
            var rawValue = String(trimmed[trimmed.index(after: eqIdx)...])
                .trimmingCharacters(in: .whitespaces)

            rawValue = stripInlineComment(rawValue)
            let value = parseValue(rawValue)

            if currentPath.isEmpty {
                root[key] = value
            } else {
                setNested(&root, path: currentPath, key: key, value: value)
            }
        }

        return root
    }

    private static func stripInlineComment(_ raw: String) -> String {
        if raw.hasPrefix("\"") {
            if let closeIdx = raw.dropFirst().firstIndex(of: "\"") {
                return String(raw[raw.startIndex...closeIdx])
            }
            return raw
        }
        if let hashIdx = raw.firstIndex(of: "#") {
            return String(raw[raw.startIndex..<hashIdx])
                .trimmingCharacters(in: .whitespaces)
        }
        return raw
    }

    private static func parseValue(_ raw: String) -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)

        if trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count >= 2 {
            return String(trimmed.dropFirst().dropLast())
        }

        if trimmed == "true" { return true }
        if trimmed == "false" { return false }

        if !trimmed.contains("."), let intVal = Int(trimmed) {
            return intVal
        }

        if let doubleVal = Double(trimmed) {
            return doubleVal
        }

        return trimmed
    }

    private static func ensurePath(_ root: inout [String: Any], path: [String]) {
        var current = root
        var keyPath: [String] = []
        for segment in path {
            keyPath.append(segment)
            if current[segment] == nil {
                setNestedDict(&root, path: keyPath, dict: [:])
            }
            current = getNestedDict(root, path: keyPath) ?? [:]
        }
    }

    private static func setNested(_ root: inout [String: Any], path: [String], key: String, value: Any) {
        var parentRef: [String: Any] = getNestedDict(root, path: path) ?? [:]
        parentRef[key] = value
        setNestedDict(&root, path: path, dict: parentRef)
    }

    private static func getNestedDict(_ root: [String: Any], path: [String]) -> [String: Any]? {
        var current = root
        for segment in path {
            guard let next = current[segment] as? [String: Any] else { return nil }
            current = next
        }
        return current
    }

    private static func setNestedDict(_ root: inout [String: Any], path: [String], dict: [String: Any]) {
        guard !path.isEmpty else { return }
        if path.count == 1 {
            if let existing = root[path[0]] as? [String: Any], dict.isEmpty {
                root[path[0]] = existing
            } else if let existing = root[path[0]] as? [String: Any] {
                var merged = existing
                for (k, v) in dict { merged[k] = v }
                root[path[0]] = merged
            } else {
                root[path[0]] = dict
            }
            return
        }
        var sub = (root[path[0]] as? [String: Any]) ?? [:]
        setNestedDict(&sub, path: Array(path.dropFirst()), dict: dict)
        root[path[0]] = sub
    }
}
