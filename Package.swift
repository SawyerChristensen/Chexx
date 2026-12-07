// swift-tools-version: 6.0
import PackageDescription

// HexChessKit: everything more than one target shares, and everything worth testing without a
// simulator. `swift test` from this folder runs every test in it.
//
//   HexChessKit/Core         the rules. Imports nothing, not even Foundation.
//   HexChessKit/Engine       the CPU. Imports only Core.
//   HexChessKit/Formats      saved games, online games and iMessage links, old and new.
//   HexChessKit/UI           SwiftUI shared by the app and its extensions.
//   HexChessKit/CommandLine  the `hexchess` tool: move counts, speed, CPU matches, puzzles.
//   HexChessKit/Plugins      lists the variants in Core/Variants while Core builds.
//   Tests/<module>           each module's tests. Tests/App and Tests/AppUI belong to Xcode.
let package = Package(
    name: "HexChessKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HexChessCore", targets: ["HexChessCore"]),
        .library(name: "HexChessEngine", targets: ["HexChessEngine"]),
        .library(name: "HexChessFormats", targets: ["HexChessFormats"]),
        .library(name: "HexChessUI", targets: ["HexChessUI"]),
    ],
    targets: [
        // Each variant is a file in Core/Variants; the plugin lists them as `Variant.all`.
        .target(name: "HexChessCore", path: "HexChessKit/Core", plugins: ["VariantCatalog"]),
        .plugin(
            name: "VariantCatalog",
            capability: .buildTool(),
            dependencies: ["VariantCatalogWriter"],
            path: "HexChessKit/Plugins/VariantCatalog"
        ),
        .executableTarget(name: "VariantCatalogWriter", path: "HexChessKit/Plugins/VariantCatalogWriter"),
        .target(name: "HexChessEngine", dependencies: ["HexChessCore"], path: "HexChessKit/Engine"),
        .target(name: "HexChessFormats", dependencies: ["HexChessCore"], path: "HexChessKit/Formats"),
        .target(
            name: "HexChessUI",
            dependencies: ["HexChessCore"],
            path: "HexChessKit/UI",
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "hexchess",
            dependencies: ["HexChessCore", "HexChessEngine", "HexChessFormats", "HexChess1x"],
            path: "HexChessKit/CommandLine"
        ),

        // 1.x's rules and CPU, frozen, to compare against. Nothing that ships may depend on it.
        .target(
            name: "HexChess1x",
            path: "Tests/Support/Oracle",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Recorded 1.x games, random games and made-up variants.
        .target(
            name: "HexChessTestSupport",
            dependencies: ["HexChessCore"],
            path: "Tests/Support",
            exclude: ["Oracle", "Fixtures", "Wire"]
        ),
        .testTarget(
            name: "HexChessCoreTests",
            dependencies: ["HexChessCore", "HexChess1x", "HexChessTestSupport"],
            path: "Tests/Core"
        ),
        .testTarget(
            name: "HexChessEngineTests",
            dependencies: ["HexChessCore", "HexChessEngine", "HexChessFormats", "HexChessTestSupport"],
            path: "Tests/Engine"
        ),
        .testTarget(
            name: "HexChessFormatsTests",
            dependencies: ["HexChessCore", "HexChessFormats", "HexChessTestSupport"],
            path: "Tests/Formats"
        ),
        .testTarget(
            name: "HexChessUIUnitTests",
            dependencies: ["HexChessUI", "HexChessTestSupport"],
            path: "Tests/UI"
        ),
    ]
)
