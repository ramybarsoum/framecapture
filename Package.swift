// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FrameCapture",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FrameCapture", targets: ["FrameCapture"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .executableTarget(
            name: "FrameCapture",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "FrameCaptureTests", dependencies: ["FrameCapture"])
    ]
)
