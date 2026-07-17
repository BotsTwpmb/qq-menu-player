// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "QQMenuPlayer",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "QQMenuPlayer", targets: ["QQMenuPlayer"])
    ],
    targets: [
        .target(
            name: "QQMenuPlayer",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .testTarget(
            name: "QQMenuPlayerTests",
            dependencies: ["QQMenuPlayer"]
        )
    ],
    swiftLanguageModes: [.v6]
)
