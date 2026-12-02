// swift-tools-version: 6.0
import PackageDescription

// The board and the other views shared by the app and the iMessage extension. Separate from
// HexChessKit so that testing the rules never compiles SwiftUI.
let package = Package(
    name: "HexChessUI",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HexChessUI", targets: ["HexChessUI"])
    ],
    dependencies: [
        .package(path: "../HexChessKit")
    ],
    targets: [
        .target(
            name: "HexChessUI",
            dependencies: [.product(name: "HexChessCore", package: "HexChessKit")],
            resources: [.process("Resources")]
        ),
        // Not "HexChessUITests", which are the app's UI tests.
        .testTarget(name: "HexChessUIUnitTests", dependencies: ["HexChessUI"]),
    ]
)
