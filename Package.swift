// swift-tools-version:5.9
// The match engine, the game world, the careers and storage, built on macOS for fast tests.
// The app itself is built from ShoesBall.xcodeproj.
import PackageDescription

let package = Package(
    name: "ShoesBallCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "ShoesBallCore", targets: ["ShoesBallCore"])],
    targets: [
        .target(name: "ShoesBallCore", path: "ShoesBallCore"),
        .testTarget(name: "ShoesBallCoreTests", dependencies: ["ShoesBallCore"], path: "ShoesBallTests"),
    ]
)
