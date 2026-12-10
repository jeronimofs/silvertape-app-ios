// swift-tools-version: 6.0
// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import PackageDescription

let package = Package(
    name: "SilverTape",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "FediverseKit", targets: ["FediverseKit"]),
        .library(name: "ContentKit", targets: ["ContentKit"]),
        .library(name: "SummarizationKit", targets: ["SummarizationKit"]),
    ],
    targets: [
        .target(
            name: "FediverseKit",
            path: "Sources/FediverseKit"
        ),
        .target(
            name: "ContentKit",
            path: "Sources/ContentKit"
        ),
        .target(
            name: "SummarizationKit",
            dependencies: ["ContentKit"],
            path: "Sources/SummarizationKit"
        ),
        .testTarget(
            name: "FediverseKitTests",
            dependencies: ["FediverseKit"],
            path: "Tests/FediverseKitTests"
        ),
        .testTarget(
            name: "ContentKitTests",
            dependencies: ["ContentKit"],
            path: "Tests/ContentKitTests"
        ),
        .testTarget(
            name: "SummarizationKitTests",
            dependencies: ["SummarizationKit"],
            path: "Tests/SummarizationKitTests"
        ),
    ]
)
