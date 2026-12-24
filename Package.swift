// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Windowflight",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Windowflight",
            resources: [.copy("Resources")]
        )
    ]
)
