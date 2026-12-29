// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "safe_keyboard_flutter",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "safe-keyboard-flutter", targets: ["safe_keyboard_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "safe_keyboard_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
