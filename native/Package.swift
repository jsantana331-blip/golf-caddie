// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CaddieCore",
    products: [.library(name: "CaddieCore", targets: ["CaddieCore"])],
    targets: [
        .target(name: "CaddieCore", path: "Core"),
        .testTarget(name: "CaddieCoreTests", dependencies: ["CaddieCore"], path: "Tests")
    ]
)
