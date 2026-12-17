// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SpeaklyKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SpeaklyCore", targets: ["SpeaklyCore"]),
        .library(name: "SpeaklyServices", targets: ["SpeaklyServices"]),
        .library(name: "SpeaklyFeatures", targets: ["SpeaklyFeatures"]),
    ],
    targets: [
        .target(name: "SpeaklyCore"),
        .target(name: "CaptureBuffer"),
        .target(name: "SpeaklyServices", dependencies: ["SpeaklyCore", "CaptureBuffer"]),
        .target(name: "SpeaklyFeatures", dependencies: ["SpeaklyCore"],
                swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "SpeaklyCoreTests", dependencies: ["SpeaklyCore", "CaptureBuffer", "SpeaklyServices", "SpeaklyFeatures"]),
    ]
)
