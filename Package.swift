// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FrameCapture",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FrameCapture", targets: ["FrameCapture"])],
    targets: [
        .executableTarget(name: "FrameCapture"),
        .testTarget(name: "FrameCaptureTests", dependencies: ["FrameCapture"])
    ]
)
