// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClaudeCheck",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "ClaudeCheckCore", targets: ["ClaudeCheckCore"]),
        .executable(name: "ClaudeCheck", targets: ["ClaudeCheck"])
    ],
    targets: [
        .target(
            name: "ClaudeCheckCore",
            path: "Sources/ClaudeCheckCore"
        ),
        .executableTarget(
            name: "ClaudeCheck",
            dependencies: ["ClaudeCheckCore"],
            path: "Sources/ClaudeCheck"
        ),
        .testTarget(
            name: "ClaudeCheckCoreTests",
            dependencies: ["ClaudeCheckCore"],
            path: "Tests/ClaudeCheckCoreTests",
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
