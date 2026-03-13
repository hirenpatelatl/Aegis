// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Aegis",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Aegis", targets: ["Aegis"]),
        .executable(name: "aegis-cli", targets: ["aegis-cli"])
    ],
    targets: [
        .executableTarget(
            name: "Aegis",
            path: "Sources/Aegis"
        ),
        .executableTarget(
            name: "aegis-cli",
            path: "Sources/aegis-cli"
        )
    ]
)