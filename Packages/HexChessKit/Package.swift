// swift-tools-version: 6.0
import PackageDescription

// The rules, the CPU and the saved-game formats. No UI, no Firebase.
// `swift test` from this folder needs no simulator.
let package = Package(
    name: "HexChessKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HexChessCore", targets: ["HexChessCore"]),
        .library(name: "HexChessFormats", targets: ["HexChessFormats"]),
        .library(name: "HexChessEngine", targets: ["HexChessEngine"]),
    ],
    targets: [
        // Imports nothing, not even Foundation, so it builds anywhere Swift does.
        .target(name: "HexChessCore"),
        // The CPU. Also imports nothing else.
        .target(name: "HexChessEngine", dependencies: ["HexChessCore"]),
        // Saved games, online games and iMessage links, old and new.
        .target(name: "HexChessFormats", dependencies: ["HexChessCore"]),
        // Move counts, speed, matches between CPUs, and games for training. Not shipped.
        .executableTarget(
            name: "hexchess",
            dependencies: ["HexChessCore", "HexChessEngine", "HexChessFormats", "HexChess1x"]
        ),

        // 1.x, frozen. For tests and engine matches only; nothing that ships may depend on it.
        .target(
            name: "HexChess1x",
            path: "Oracle/HexChess1x",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),

        // Fixtures, random games and made-up variants.
        .target(
            name: "HexChessTestSupport",
            dependencies: ["HexChessCore"],
            path: "Tests/Support"
        ),
        .testTarget(
            name: "HexChessCoreTests",
            dependencies: ["HexChessCore", "HexChess1x", "HexChessTestSupport"]
        ),
        .testTarget(
            name: "HexChessFormatsTests",
            dependencies: ["HexChessCore", "HexChessFormats", "HexChessTestSupport"]
        ),
        .testTarget(
            name: "HexChessEngineTests",
            dependencies: ["HexChessCore", "HexChessEngine", "HexChessTestSupport"]
        ),
    ]
)
