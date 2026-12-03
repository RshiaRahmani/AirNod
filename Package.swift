// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Airnod",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AirnodCore",
            targets: ["AirnodCore"]
        ),
        .executable(
            name: "airnod",
            targets: ["airnod"]
        ),
        .executable(
            name: "AirnodApp",
            targets: ["AirnodApp"]
        )
    ],
    targets: [
        .target(
            name: "AirnodCore",
            linkerSettings: [
                .linkedFramework("CoreMotion"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "airnod",
            dependencies: ["AirnodCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/CLI-Info.plist"
                ])
            ]
        ),
        .executableTarget(
            name: "AirnodApp",
            dependencies: ["AirnodCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "AirnodCoreTests",
            dependencies: ["AirnodCore"]
        )
    ]
)
