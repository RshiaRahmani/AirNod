// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ihead-action",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "IHeadActionCore",
            targets: ["IHeadActionCore"]
        ),
        .executable(
            name: "ihead-action",
            targets: ["ihead-action"]
        ),
        .executable(
            name: "IHeadActionApp",
            targets: ["IHeadActionApp"]
        )
    ],
    targets: [
        .target(
            name: "IHeadActionCore",
            linkerSettings: [
                .linkedFramework("CoreMotion"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "ihead-action",
            dependencies: ["IHeadActionCore"],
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
            name: "IHeadActionApp",
            dependencies: ["IHeadActionCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "IHeadActionCoreTests",
            dependencies: ["IHeadActionCore"]
        )
    ]
)
