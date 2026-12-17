// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScreenShift",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "ScreenShift", targets: ["ScreenShift"])],
    targets: [
        .target(name: "ScreenShiftCore"),
        .executableTarget(name: "ScreenShift", dependencies: ["ScreenShiftCore"]),
        .testTarget(name: "ScreenShiftCoreTests", dependencies: ["ScreenShiftCore"])
    ]
)
