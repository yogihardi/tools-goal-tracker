// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FocusCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "FocusCore", targets: ["FocusCore"])],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.12.1")
    ],
    targets: [
        .target(name: "FocusCore", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "FocusCoreTests", dependencies: ["FocusCore"]),
    ]
)
