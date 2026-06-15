// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LigaturizerGUI",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "LigaturizerGUI",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
