// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "QQMenuPlayer",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "QQMenuPlayer", targets: ["QQMenuPlayer"]),
        .executable(name: "QQMenuPlayerApp", targets: ["QQMenuPlayerApp"])
    ],
    targets: [
        .target(
            name: "QQMenuPlayer",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "QQMenuPlayerApp",
            dependencies: ["QQMenuPlayer"]
        ),
        .testTarget(
            name: "QQMenuPlayerTests",
            dependencies: ["QQMenuPlayer"]
        )
    ],
    swiftLanguageModes: [.v6]
)
