// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "EnClip",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "EnClip", targets: ["EnClip"])
    ],
    targets: [
        .executableTarget(
            name: "EnClip",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "EnClipTests",
            dependencies: ["EnClip"]
        )
    ]
)
