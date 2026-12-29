// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RezepteCore",
    defaultLocalization: "de",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "RezepteCore",
            targets: ["RezepteCore"]
        )
    ],
    targets: [
        .target(
            name: "RezepteCore",
            path: "Sources/RezepteCore"
        ),
        .testTarget(
            name: "RezepteCoreTests",
            dependencies: ["RezepteCore"],
            path: "Tests/RezepteCoreTests"
        )
    ]
)
