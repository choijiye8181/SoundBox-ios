// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SoundBoxCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SoundBoxCore", targets: ["SoundBoxCore"])],
    targets: [
        .target(name: "SoundBoxCore"),
        .testTarget(name: "SoundBoxCoreTests", dependencies: ["SoundBoxCore"]),
    ]
)
