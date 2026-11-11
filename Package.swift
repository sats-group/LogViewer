// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "LogViewer",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "LogViewer", targets: ["LogViewer"]),
    ],
    targets: [
        .target(
            name: "LogViewer",
            swiftSettings: [
                // UI code runs on the main actor by default; parsing types opt out with `nonisolated`.
                .defaultIsolation(MainActor.self),
            ],
        ),
        .testTarget(
            name: "LogViewerTests",
            dependencies: ["LogViewer"],
        ),
    ],
)
