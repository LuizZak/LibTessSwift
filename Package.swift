// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LibTessSwift",
    products: [
        .library(
            name: "LibTessSwift",
            targets: ["LibTessSwift"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/LuizZak/MiniLexer.git", exact: "0.13.0"),
    ],
    targets: [
        .target(
            name: "libtess2"
        ),
        .target(
            name: "LibTessSwift",
            dependencies: ["libtess2"]
        ),
        .testTarget(
            name: "LibTessSwiftTests",
            dependencies: ["LibTessSwift", "MiniLexer"],
            resources: [
                .copy("Resources"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
