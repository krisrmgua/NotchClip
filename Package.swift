// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchClip",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NotchClip", targets: ["NotchClip"]),
    ],
    targets: [
        // Pure logic: classification, encryption, storage. No UI, so it is unit tested.
        .target(
            name: "NotchCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        // The app: notch window, clipboard monitor, SwiftUI views.
        .executableTarget(
            name: "NotchClip",
            dependencies: ["NotchCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "NotchCoreTests",
            dependencies: ["NotchCore"]
        ),
    ]
)
