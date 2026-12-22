// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Penrose",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PenroseCore", targets: ["PenroseCore"]),
        .executable(name: "Penrose", targets: ["PenroseApp"])
    ],
    targets: [
        .target(name: "PenroseCore"),
        .executableTarget(name: "PenroseApp", dependencies: ["PenroseCore"]),
        .executableTarget(name: "PenroseChecks", dependencies: ["PenroseCore"], path: "Tests/PenroseCoreTests")
    ]
)
