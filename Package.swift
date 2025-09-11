// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "PDFPiiScrubber",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
        .tvOS(.v13),
        .watchOS(.v6)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "PDFPiiScrubber",
            targets: ["PDFPiiScrubber"]
        ),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "PDFPiiScrubber",
            dependencies: []
        ),
        .testTarget(
            name: "PDFPiiScrubberTests",
            dependencies: ["PDFPiiScrubber"]
        ),
    ]
)
