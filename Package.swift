// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Edgewise",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure logic: no system calls, fully unit-tested.
        .target(name: "TrackpadCore"),
        .executableTarget(name: "Edgewise", dependencies: ["TrackpadCore"]),
        .testTarget(name: "TrackpadCoreTests", dependencies: ["TrackpadCore"]),
    ],
    swiftLanguageModes: [.v5]
)
