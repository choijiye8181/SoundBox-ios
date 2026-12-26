// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MP3BoxCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MP3BoxCore", targets: ["MP3BoxCore"])],
    targets: [
        .target(name: "MP3BoxCore"),
        .testTarget(name: "MP3BoxCoreTests", dependencies: ["MP3BoxCore"]),
    ]
)
