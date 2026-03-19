// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Lume",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CTerminal",
            path: "Sources/CTerminal",
            publicHeadersPath: "include"
        ),
        .target(
            name: "Terminal",
            dependencies: ["CTerminal"],
            path: "Sources/Terminal"
        ),
        .target(
            name: "TerminalUI",
            dependencies: ["Terminal", "Config"],
            path: "Sources/TerminalUI"
        ),
        .target(
            name: "Config",
            path: "Sources/Config"
        ),
        .executableTarget(
            name: "Lume",
            dependencies: ["TerminalUI", "Config"],
            path: "Sources/Lume"
        ),
        .testTarget(
            name: "TerminalTests",
            dependencies: ["Terminal"],
            path: "Tests/TerminalTests"
        ),
        .testTarget(
            name: "ConfigTests",
            dependencies: ["Config"],
            path: "Tests/ConfigTests"
        ),
        .testTarget(
            name: "TerminalUITests",
            dependencies: ["TerminalUI"],
            path: "Tests/TerminalUITests"
        ),
    ]
)
