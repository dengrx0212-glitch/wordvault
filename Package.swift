// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "WordVault",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "WordVault", targets: ["WordVaultApp"]),
        .executable(name: "WordVaultChecks", targets: ["WordVaultChecks"]),
        .library(name: "WordVaultCore", targets: ["WordVaultCore"])
    ],
    targets: [
        .target(name: "WordVaultCore"),
        .executableTarget(
            name: "WordVaultApp",
            dependencies: ["WordVaultCore"]
        ),
        .executableTarget(
            name: "WordVaultChecks",
            dependencies: ["WordVaultCore"]
        )
    ]
)
