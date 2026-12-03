// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MacServerConnect",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ServerConnectCore", targets: ["ServerConnectCore"]),
        .executable(name: "MacServerConnect", targets: ["MacServerConnect"])
    ],
    targets: [
        .target(
            name: "FinderFavoritesBridge",
            linkerSettings: [.linkedFramework("CoreServices")]
        ),
        .target(name: "ServerConnectCore", dependencies: ["FinderFavoritesBridge"]),
        .executableTarget(name: "MacServerConnect", dependencies: ["ServerConnectCore"]),
        .testTarget(name: "ServerConnectCoreTests", dependencies: ["ServerConnectCore"])
    ]
)
