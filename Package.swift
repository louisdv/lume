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
            dependencies: ["Terminal"],
            path: "Sources/TerminalUI"
        ),
        .executableTarget(
            name: "Lume",
            dependencies: ["TerminalUI"],
            path: "Sources/Lume"
        ),
        .testTarget(
            name: "TerminalTests",
            dependencies: ["Terminal"],
            path: "Tests/TerminalTests"
        ),
    ]
)
