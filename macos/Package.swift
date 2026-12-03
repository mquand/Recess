// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Recess",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Recess",
            path: "Sources/Recess"
        )
    ]
)
