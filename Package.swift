// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SiriTimer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "SiriTimer", path: "Sources/SiriTimer")
    ]
)
