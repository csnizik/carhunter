// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Carhunter",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Carhunter",
            path: "Sources/Carhunter"
        )
    ]
)
